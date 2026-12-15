package main

import (
	"crypto/subtle"
	"errors"
	"maps"
	"net"
	"net/http"
	"strconv"
	"strings"
	"time"
)

type telegramAccess struct {
	Status      string    `json:"status"`
	Request     string    `json:"request"`
	RequestedAt time.Time `json:"requestedAt"`
}
type telegramCode struct {
	Identity string    `json:"identity"`
	Expires  time.Time `json:"expires"`
}
type telegramInput struct {
	Action     string `json:"action"`
	TelegramID int64  `json:"telegramId"`
	ActorID    int64  `json:"actorId"`
	Request    string `json:"request"`
	Code       string `json:"code"`
}

func (s *server) configureTelegram(key, admins string) error {
	if len(key) < 32 {
		return errors.New("TELEGRAM_BRIDGE_KEY must contain at least 32 characters")
	}
	ids := map[int64]bool{}
	for _, raw := range strings.Split(admins, ",") {
		id, err := strconv.ParseInt(strings.TrimSpace(raw), 10, 64)
		if err != nil || id <= 0 {
			return errors.New("TELEGRAM_ADMIN_IDS must contain positive Telegram IDs")
		}
		ids[id] = true
	}
	s.telegramKey, s.telegramAdmins = key, ids
	return nil
}

// Копируем только изменяемые карты авторизации; финансовый журнал не меняется.
func (s *server) copyAuthState() State {
	previous := s.state
	s.state.Users = maps.Clone(s.state.Users)
	s.state.Sessions = maps.Clone(s.state.Sessions)
	s.state.TelegramAccess = maps.Clone(s.state.TelegramAccess)
	s.state.TelegramCodes = maps.Clone(s.state.TelegramCodes)
	return previous
}

func (s *server) serveTelegram(w http.ResponseWriter, r *http.Request) {
	if s.telegramKey == "" {
		fail(w, 404, "not found")
		return
	}
	if r.URL.Path == "/telegram/access" {
		key := strings.TrimPrefix(r.Header.Get("Authorization"), "Bearer ")
		if subtle.ConstantTimeCompare([]byte(digest(key)), []byte(digest(s.telegramKey))) != 1 {
			fail(w, 401, "unauthorized bridge")
			return
		}
	}
	var in telegramInput
	if decode(w, r, &in) != nil {
		fail(w, 400, "invalid request")
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	now := s.now()
	if r.URL.Path == "/auth/telegram" {
		s.redeemTelegram(w, r, in.Code, now)
		return
	}
	if in.TelegramID <= 0 || in.TelegramID > 9007199254740991 {
		fail(w, 400, "invalid Telegram ID")
		return
	}
	identity := "tg:" + strconv.FormatInt(in.TelegramID, 10)
	access := s.state.TelegramAccess[identity]
	if in.Action != "request" && !s.telegramAdmins[in.ActorID] {
		fail(w, 403, "admin required")
		return
	}
	if in.Action != "request" && (in.Request == "" || in.Request != access.Request) {
		fail(w, 409, "request is stale")
		return
	}
	previous := s.copyAuthState()
	result := map[string]string{}
	switch in.Action {
	case "request":
		if now.Sub(access.RequestedAt) < time.Minute {
			s.state = previous
			fail(w, 429, "try later")
			return
		}
		access.RequestedAt = now
		if access.Status != "approved" {
			access.Status = "pending"
			access.Request = randomID()[:16]
		} else {
			result["code"] = s.issueTelegramCode(identity, now)
		}
	case "approve", "reject":
		if access.Status != "pending" {
			s.state = previous
			fail(w, 409, "request already handled")
			return
		}
		access.Status = "rejected"
		if in.Action == "approve" {
			access.Status = "approved"
			result["code"] = s.issueTelegramCode(identity, now)
		}
	case "revoke":
		if access.Status != "approved" {
			s.state = previous
			fail(w, 409, "access is not approved")
			return
		}
		access.Status = "revoked"
		for token, session := range s.state.Sessions {
			if session.Email == identity {
				delete(s.state.Sessions, token)
			}
		}
		for hash, code := range s.state.TelegramCodes {
			if code.Identity == identity {
				delete(s.state.TelegramCodes, hash)
			}
		}
	default:
		s.state = previous
		fail(w, 400, "invalid action")
		return
	}
	s.state.TelegramAccess[identity] = access
	if err := writeJSON(s.file, s.state); err != nil {
		s.state = previous
		fail(w, 500, "storage unavailable")
		return
	}
	result["status"], result["request"] = access.Status, access.Request
	reply(w, 200, result)
}

func (s *server) issueTelegramCode(identity string, now time.Time) string {
	for hash, code := range s.state.TelegramCodes {
		if code.Identity == identity || !now.Before(code.Expires) {
			delete(s.state.TelegramCodes, hash)
		}
	}
	code := randomID()[:24]
	s.state.TelegramCodes[digest(code)] = telegramCode{Identity: identity, Expires: now.Add(10 * time.Minute)}
	return code
}

func (s *server) redeemTelegram(w http.ResponseWriter, r *http.Request, raw string, now time.Time) {
	ip, _, _ := net.SplitHostPort(r.RemoteAddr)
	if s.trustedProxy != nil && s.trustedProxy.Equal(net.ParseIP(ip)) {
		forwarded := net.ParseIP(strings.TrimSpace(r.Header.Get("X-Forwarded-For")))
		if forwarded == nil {
			fail(w, 400, "invalid client address")
			return
		}
		ip = forwarded.String()
	}
	for address, requests := range s.requests {
		recent := []time.Time{}
		for _, at := range requests {
			if now.Sub(at) < time.Hour {
				recent = append(recent, at)
			}
		}
		if len(recent) == 0 {
			delete(s.requests, address)
		} else {
			s.requests[address] = recent
		}
	}
	if len(s.requests[ip]) >= 30 {
		fail(w, 429, "try later")
		return
	}
	s.requests[ip] = append(s.requests[ip], now)
	hash := digest(strings.ToLower(strings.TrimSpace(raw)))
	code, exists := s.state.TelegramCodes[hash]
	if !exists || !now.Before(code.Expires) || s.state.TelegramAccess[code.Identity].Status != "approved" {
		fail(w, 401, "invalid or expired code")
		return
	}
	previous := s.copyAuthState()
	delete(s.state.TelegramCodes, hash)
	if !s.signIn(w, code.Identity, now) {
		s.state = previous
	}
}
