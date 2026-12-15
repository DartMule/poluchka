package main

import (
	"encoding/json"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"
)

func TestUIFixture(t *testing.T) {
	if os.Getenv("POLUCHKA_UI_FIXTURE") != "1" {
		t.Skip("manual Flutter fixture")
	}
	var mu sync.Mutex
	codes := map[string]string{}
	offline := false
	s, err := openServer(filepath.Join(t.TempDir(), "state.json"), func(email, code string) error { mu.Lock(); defer mu.Unlock(); codes[email] = code; return nil })
	if err != nil {
		t.Fatal(err)
	}
	s.configureTelegram(strings.Repeat("f", 64), "42")
	current := time.Now()
	s.now = func() time.Time { return current }
	handler := http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/test-telegram-code":
			var in struct {
				TelegramID int64 `json:"telegramId"`
			}
			json.NewDecoder(r.Body).Decode(&in)
			s.mu.Lock()
			identity := "tg:" + strconv.FormatInt(in.TelegramID, 10)
			s.state.TelegramAccess[identity] = telegramAccess{Status: "approved", Request: "0123456789abcdef"}
			code := s.issueTelegramCode(identity, time.Now())
			s.mu.Unlock()
			reply(w, 200, map[string]string{"code": code})
		case "/test-mail":
			var in struct {
				Email string `json:"email"`
			}
			json.NewDecoder(r.Body).Decode(&in)
			mu.Lock()
			code := codes[in.Email]
			mu.Unlock()
			reply(w, 200, map[string]string{"code": code})
		case "/test-network":
			var in struct {
				Offline bool `json:"offline"`
			}
			json.NewDecoder(r.Body).Decode(&in)
			mu.Lock()
			offline = in.Offline
			mu.Unlock()
			reply(w, 200, map[string]bool{"ok": true})
		default:
			mu.Lock()
			down := offline
			mu.Unlock()
			if down {
				fail(w, 503, "test outage")
				return
			}
			if r.URL.Path == "/auth/request" {
				s.mu.Lock()
				current = current.Add(61 * time.Second)
				s.mu.Unlock()
			}
			s.ServeHTTP(w, r)
		}
	})
	t.Log("UI fixture listening on 127.0.0.1:18080")
	if err := http.ListenAndServe("127.0.0.1:18080", handler); err != nil {
		t.Fatal(err)
	}
}
