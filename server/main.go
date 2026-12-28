package main

import (
	"bytes"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/hex"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"log"
	"math/big"
	"net"
	"net/http"
	"net/mail"
	"os"
	"os/signal"
	"path/filepath"
	"strings"
	"sync"
	"syscall"
	"time"
)

type Event struct {
	ID      string          `json:"id"`
	Entity  string          `json:"entity"`
	Kind    string          `json:"kind"`
	Parents []string        `json:"parents"`
	Data    json.RawMessage `json:"data"`
}
type User struct {
	Budget string  `json:"budget"`
	Events []Event `json:"events"`
}
type Session struct {
	Email   string    `json:"email"`
	Expires time.Time `json:"expires"`
}
type State struct {
	Version        int                       `json:"version"`
	Users          map[string]User           `json:"users"`
	Sessions       map[string]Session        `json:"sessions"`
	TelegramAccess map[string]telegramAccess `json:"telegramAccess,omitempty"`
	TelegramCodes  map[string]telegramCode   `json:"telegramCodes,omitempty"`
}
type challenge struct {
	digest        string
	expires, sent time.Time
	attempts      int
}
type server struct {
	telegramKey    string
	telegramAdmins map[int64]bool
	trustedProxy   net.IP
	mu             sync.Mutex
	file           string
	state          State
	codes          map[string]challenge
	requests       map[string][]time.Time
	send           func(string, string) error
	now            func() time.Time
}

func randomID() string {
	b := make([]byte, 32)
	if _, err := rand.Read(b); err != nil {
		panic(err)
	}
	return hex.EncodeToString(b)
}
func digest(value string) string {
	sum := sha256.Sum256([]byte(value))
	return hex.EncodeToString(sum[:])
}
func openServer(file string, send func(string, string) error) (*server, error) {
	s := &server{file: file, codes: map[string]challenge{}, requests: map[string][]time.Time{}, send: send, now: time.Now}
	s.state = State{Version: 1, Users: map[string]User{}, Sessions: map[string]Session{}}
	b, err := os.ReadFile(file)
	if err == nil {
		if err = json.Unmarshal(b, &s.state); err != nil {
			return nil, err
		}
		if s.state.Version != 1 || s.state.Users == nil || s.state.Sessions == nil {
			return nil, errors.New("unsupported state")
		}
	} else if !os.IsNotExist(err) {
		return nil, err
	}
	if s.state.TelegramAccess == nil {
		s.state.TelegramAccess = map[string]telegramAccess{}
	}
	if s.state.TelegramCodes == nil {
		s.state.TelegramCodes = map[string]telegramCode{}
	}
	return s, nil
}
func writeJSON(file string, value any) error {
	if err := os.MkdirAll(filepath.Dir(file), 0700); err != nil {
		return err
	}
	b, err := json.Marshal(value)
	if err != nil {
		return err
	}
	f, err := os.CreateTemp(filepath.Dir(file), ".state-*")
	if err != nil {
		return err
	}
	defer os.Remove(f.Name())
	if err = f.Chmod(0600); err == nil {
		_, err = f.Write(b)
	}
	if err == nil {
		err = f.Sync()
	}
	closeErr := f.Close()
	if err != nil {
		return err
	}
	if closeErr != nil {
		return closeErr
	}
	if err = os.Rename(f.Name(), file); err != nil {
		return err
	}
	dir, err := os.Open(filepath.Dir(file))
	if err != nil {
		return err
	}
	defer dir.Close()
	return dir.Sync()
}
func (s *server) backup(file string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	return writeJSON(file, s.state)
}
func reply(w http.ResponseWriter, code int, value any) {
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Cache-Control", "no-store")
	w.WriteHeader(code)
	json.NewEncoder(w).Encode(value)
}
func fail(w http.ResponseWriter, code int, message string) {
	reply(w, code, map[string]string{"error": message})
}
func emailAddress(raw string) (string, error) {
	email := strings.ToLower(strings.TrimSpace(raw))
	a, err := mail.ParseAddress(email)
	if err != nil || a.Address != email || len(email) > 254 {
		return "", errors.New("invalid email")
	}
	return email, nil
}
func decode(w http.ResponseWriter, r *http.Request, target any) error {
	d := json.NewDecoder(http.MaxBytesReader(w, r.Body, 8<<20))
	d.DisallowUnknownFields()
	if err := d.Decode(target); err != nil {
		return err
	}
	if d.Decode(&struct{}{}) != io.EOF {
		return errors.New("trailing data")
	}
	return nil
}

type authInput struct {
	Email string `json:"email"`
	Code  string `json:"code"`
}
type syncInput struct {
	Events []Event `json:"events"`
}
type bufferedResponse struct {
	headers http.Header
	body    bytes.Buffer
	code    int
}

func (b *bufferedResponse) Header() http.Header            { return b.headers }
func (b *bufferedResponse) WriteHeader(code int)           { b.code = code }
func (b *bufferedResponse) Write(data []byte) (int, error) { return b.body.Write(data) }
func (s *server) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	if r.Method == http.MethodGet && r.URL.Path == "/healthz" {
		reply(w, http.StatusOK, map[string]string{"status": "ok"})
		return
	}
	if r.Method != "POST" {
		fail(w, 405, "POST required")
		return
	}
	if r.URL.Path == "/auth/telegram" || r.URL.Path == "/telegram/access" {
		s.serveTelegram(w, r)
		return
	}
	if s.telegramKey != "" && (r.URL.Path == "/auth/request" || r.URL.Path == "/auth/verify") {
		fail(w, 404, "not found")
		return
	}
	var auth authInput
	var batch syncInput
	var target any
	switch r.URL.Path {
	case "/auth/request", "/auth/verify":
		target = &auth
	case "/auth/debug":
		host, _, err := net.SplitHostPort(r.RemoteAddr)
		if !debugAuth || err != nil || !net.ParseIP(host).IsLoopback() {
			fail(w, 404, "not found")
			return
		}
		target = &auth
	case "/sync":
		target = &batch
	default:
		fail(w, 404, "not found")
		return
	}
	if decode(w, r, target) != nil {
		fail(w, 400, "invalid request")
		return
	}
	buffered := &bufferedResponse{headers: make(http.Header), code: 200}
	s.handle(buffered, r, auth, batch)
	for key, values := range buffered.headers {
		w.Header()[key] = values
	}
	w.WriteHeader(buffered.code)
	w.Write(buffered.body.Bytes())
}
func (s *server) handle(w http.ResponseWriter, r *http.Request, auth authInput, batch syncInput) {
	s.mu.Lock()
	defer s.mu.Unlock()
	now := s.now()
	switch r.URL.Path {
	case "/auth/debug":
		email, err := emailAddress(auth.Email)
		if err != nil {
			fail(w, 400, "invalid email")
			return
		}
		s.signIn(w, email, now)
	case "/auth/request":
		in := auth
		email, err := emailAddress(in.Email)
		if err != nil {
			fail(w, 400, "invalid email")
			return
		}
		ip, _, _ := net.SplitHostPort(r.RemoteAddr)
		// Только настроенный proxy может сообщать адрес клиента.
		if s.trustedProxy != nil && s.trustedProxy.Equal(net.ParseIP(ip)) {
			forwarded := net.ParseIP(strings.TrimSpace(r.Header.Get("X-Forwarded-For")))
			if forwarded == nil {
				fail(w, 400, "invalid client address")
				return
			}
			ip = forwarded.String()
		}
		// Ограничение действует и для новых адресов, чтобы не рассылать письма без лимита.
		recent := []time.Time{}
		for _, at := range s.requests[ip] {
			if now.Sub(at) < time.Hour {
				recent = append(recent, at)
			}
		}
		if len(recent) >= 30 || now.Sub(s.codes[email].sent) < time.Minute {
			fail(w, 429, "try later")
			return
		}
		s.requests[ip] = append(recent, now)
		for address, c := range s.codes {
			if now.After(c.expires) {
				delete(s.codes, address)
			}
		}
		for address, times := range s.requests {
			if len(times) > 0 && now.Sub(times[len(times)-1]) >= time.Hour {
				delete(s.requests, address)
			}
		}
		number, err := rand.Int(rand.Reader, big.NewInt(1000000))
		if err != nil {
			fail(w, 500, "random generator unavailable")
			return
		}
		code := fmt.Sprintf("%06d", number.Int64())
		s.codes[email] = challenge{digest: digest(code), sent: now, expires: now.Add(10 * time.Minute)}
		s.mu.Unlock()
		err = s.send(email, code)
		s.mu.Lock()
		if err != nil {
			delete(s.codes, email)
			log.Printf("mail delivery failed: %v", err)
			fail(w, 503, "mail delivery unavailable")
			return
		}
		reply(w, 200, map[string]bool{"sent": true})
	case "/auth/verify":
		in := auth
		email, err := emailAddress(in.Email)
		c, ok := s.codes[email]
		if err != nil || !ok || !now.Before(c.expires) || c.attempts >= 5 {
			fail(w, 401, "invalid or expired code")
			return
		}
		c.attempts++
		s.codes[email] = c
		if subtle.ConstantTimeCompare([]byte(c.digest), []byte(digest(in.Code))) != 1 {
			fail(w, 401, "invalid or expired code")
			return
		}
		s.signIn(w, email, now)
	case "/sync":
		token := strings.TrimPrefix(r.Header.Get("Authorization"), "Bearer ")
		session, ok := s.state.Sessions[digest(token)]
		if !ok || !now.Before(session.Expires) {
			fail(w, 401, "sign in required")
			return
		}
		in := batch
		if len(in.Events) > 10000 {
			fail(w, 400, "too many events")
			return
		}
		user := s.state.Users[session.Email]
		events := user.Events
		if len(in.Events) > 0 {
			merged, err := mergeEvents(events, in.Events)
			if err != nil {
				fail(w, 409, err.Error())
				return
			}
			if len(merged) != len(events) {
				previous := user
				user.Events = merged
				s.state.Users[session.Email] = user
				if err = writeJSON(s.file, s.state); err != nil {
					s.state.Users[session.Email] = previous
					fail(w, 500, "storage unavailable")
					return
				}
				events = merged
			}
		}
		cursor := r.Header.Get("X-Sync-Cursor")
		start := 0
		// После восстановления другой истории отдаём весь журнал.
		var count int
		if _, err := fmt.Sscanf(cursor, "%d:", &count); err == nil && count > 0 && count <= len(events) && syncCursor(events[:count]) == cursor {
			start = count
		}
		reply(w, 200, map[string]any{"budget": user.Budget, "events": events[start:], "at": now.Format(time.RFC3339), "delta": start > 0, "cursor": syncCursor(events)})
	default:
		fail(w, 404, "not found")
	}
}
func (s *server) signIn(w http.ResponseWriter, email string, now time.Time) bool {
	user, exists := s.state.Users[email]
	if !exists {
		user = User{Budget: randomID(), Events: []Event{}}
	}
	token := randomID()
	key := digest(token)
	s.state.Users[email] = user
	s.state.Sessions[key] = Session{Email: email, Expires: now.Add(90 * 24 * time.Hour)}
	if err := writeJSON(s.file, s.state); err != nil {
		delete(s.state.Sessions, key)
		if !exists {
			delete(s.state.Users, email)
		}
		fail(w, 500, "storage unavailable")
		return false
	}
	delete(s.codes, email)
	reply(w, 200, map[string]string{"token": token, "budget": user.Budget, "email": email})
	return true
}
func syncCursor(events []Event) string {
	h := sha256.New()
	for _, e := range events {
		fmt.Fprintf(h, "%d:%s", len(e.ID), e.ID)
	}
	return fmt.Sprintf("%d:%x", len(events), h.Sum(nil))
}

func mergeEvents(existing, incoming []Event) ([]Event, error) {
	result := append([]Event{}, existing...)
	byID := map[string]Event{}
	entityKinds := map[string]string{}
	byEntity := map[string]Event{}
	for _, e := range existing {
		byID[e.ID] = e
		entityKinds[e.Entity] = e.Kind
		byEntity[e.Entity] = e
	}
	kinds := map[string]bool{"account": true, "operation": true, "plan": true, "payment": true, "goal": true, "contribution": true, "expected": true, "freshness": true, "review": true, "settings": true, "incomeSource": true, "incomeRule": true, "incomeAbsence": true, "eventLink": true}
	for _, e := range incoming {
		if kind, ok := entityKinds[e.Entity]; ok && kind != e.Kind {
			return nil, errors.New("entity type changed")
		}
		if e.ID == "" || len(e.ID) > 128 || e.Entity == "" || len(e.Entity) > 128 || !kinds[e.Kind] || len(e.Parents) > 100 || len(e.Data) == 0 || string(e.Data) == "null" || e.Data[0] != '{' {
			return nil, errors.New("invalid event")
		}
		if old, ok := byID[e.ID]; ok {
			a, _ := json.Marshal(old)
			b, _ := json.Marshal(e)
			if !bytesEqualJSON(a, b) {
				return nil, errors.New("event ID reused")
			}
			continue
		}
		if err := validateEvent(e, entityKinds, byEntity); err != nil {
			return nil, err
		}
		for _, parent := range e.Parents {
			p, ok := byID[parent]
			if !ok || p.Entity != e.Entity || p.Kind != e.Kind {
				return nil, errors.New("invalid parent")
			}
		}
		byID[e.ID] = e
		entityKinds[e.Entity] = e.Kind
		byEntity[e.Entity] = e
		result = append(result, e)
	}
	return result, nil
}
func bytesEqualJSON(a, b []byte) bool {
	var x, y any
	json.Unmarshal(a, &x)
	json.Unmarshal(b, &y)
	aa, _ := json.Marshal(x)
	bb, _ := json.Marshal(y)
	return string(aa) == string(bb)
}
func main() {
	restore := flag.String("restore", "", "restore backup into a missing STATE_FILE")
	flag.Parse()
	file := os.Getenv("STATE_FILE")
	if file == "" {
		file = "data/state.json"
		if debugAuth {
			file = "data/debug-state.json"
		}
	}
	if *restore != "" {
		if _, err := os.Stat(file); !os.IsNotExist(err) {
			log.Fatal("restore destination must not exist")
		}
		source, err := openServer(*restore, nil)
		if err != nil {
			log.Fatal(err)
		}
		if _, err = os.Stat(*restore); err != nil {
			log.Fatal(err)
		}
		if err = writeJSON(file, source.state); err != nil {
			log.Fatal(err)
		}
		log.Printf("restored %d budgets", len(source.state.Users))
		return
	}
	transport := func(string, string) error { return errors.New("use local debug sign-in") }
	s, err := openServer(file, transport)
	if err != nil {
		log.Fatal(err)
	}
	if !debugAuth {
		if err := s.configureTelegram(os.Getenv("TELEGRAM_BRIDGE_KEY"), os.Getenv("TELEGRAM_ADMIN_IDS")); err != nil {
			log.Fatal(err)
		}
	}
	if value := os.Getenv("TRUSTED_PROXY_IP"); value != "" {
		s.trustedProxy = net.ParseIP(value)
		if s.trustedProxy == nil {
			log.Fatal("invalid TRUSTED_PROXY_IP")
		}
	}
	interval := 24 * time.Hour
	if value := os.Getenv("BACKUP_INTERVAL"); value != "" {
		interval, err = time.ParseDuration(value)
		if err != nil || interval < time.Minute {
			log.Fatal("invalid BACKUP_INTERVAL")
		}
	}
	backupDir := os.Getenv("BACKUP_DIR")
	if backupDir == "" {
		backupDir = "data/backups"
		if debugAuth {
			backupDir = "data/debug-backups"
		}
	}
	go func() {
		ticker := time.NewTicker(interval)
		defer ticker.Stop()
		for at := range ticker.C {
			path := filepath.Join(backupDir, at.UTC().Format("20060102T150405.000000000Z")+".json")
			if err := s.backup(path); err != nil {
				log.Printf("BACKUP FAILED: %v", err)
			} else {
				log.Printf("backup created: %s", path)
			}
		}
	}()
	addr := os.Getenv("LISTEN_ADDR")
	if addr == "" {
		addr = "127.0.0.1:8080"
	}
	if debugAuth {
		host, _, err := net.SplitHostPort(addr)
		if err != nil || !net.ParseIP(host).IsLoopback() {
			log.Fatal("debug server requires a loopback LISTEN_ADDR")
		}
		log.Print("debug sign-in enabled; SMTP is disabled")
	}
	httpServer := &http.Server{Addr: addr, Handler: s, ReadHeaderTimeout: 5 * time.Second, ReadTimeout: 20 * time.Second, WriteTimeout: 30 * time.Second, IdleTimeout: 60 * time.Second}
	stop := make(chan os.Signal, 1)
	signal.Notify(stop, syscall.SIGINT, syscall.SIGTERM)
	go func() { <-stop; httpServer.Close() }()
	log.Printf("listening on %s", addr)
	if err = httpServer.ListenAndServe(); err != nil && err != http.ErrServerClosed {
		log.Fatal(err)
	}
}
