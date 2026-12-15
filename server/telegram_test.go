package main

import (
	"encoding/json"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestTelegramApprovalLoginRevokeAndPersistence(t *testing.T) {
	file := filepath.Join(t.TempDir(), "state.json")
	s, err := openServer(file, nil)
	if err != nil {
		t.Fatal(err)
	}
	key := strings.Repeat("a", 64)
	if err := s.configureTelegram(key, "42"); err != nil {
		t.Fatal(err)
	}
	now := time.Now()
	s.now = func() time.Time { return now }
	call := func(path, token string, body any) *httptest.ResponseRecorder {
		data, _ := json.Marshal(body)
		r := httptest.NewRequest("POST", path, strings.NewReader(string(data)))
		r.Header.Set("Authorization", "Bearer "+token)
		w := httptest.NewRecorder()
		s.ServeHTTP(w, r)
		return w
	}
	bridge := func(action string, user, actor int64, request string) map[string]string {
		w := call("/telegram/access", key, telegramInput{Action: action, TelegramID: user, ActorID: actor, Request: request})
		if w.Code != 200 {
			t.Fatalf("%s: %d %s", action, w.Code, w.Body.String())
		}
		var out map[string]string
		json.Unmarshal(w.Body.Bytes(), &out)
		return out
	}
	request := bridge("request", 100, 0, "")
	if request["status"] != "pending" || request["code"] != "" {
		t.Fatal(request)
	}
	if w := call("/telegram/access", "bad", telegramInput{Action: "approve", TelegramID: 100, ActorID: 42, Request: request["request"]}); w.Code != 401 {
		t.Fatal("bridge spoof", w.Code)
	}
	if w := call("/telegram/access", key, telegramInput{Action: "approve", TelegramID: 100, ActorID: 100, Request: request["request"]}); w.Code != 403 {
		t.Fatal("self approval", w.Code)
	}
	approved := bridge("approve", 100, 42, request["request"])
	raw, _ := os.ReadFile(file)
	if strings.Contains(string(raw), approved["code"]) {
		t.Fatal("plaintext code persisted")
	}
	restored, err := openServer(file, nil)
	if err != nil {
		t.Fatal(err)
	}
	s = restored
	s.configureTelegram(key, "42")
	s.now = func() time.Time { return now }
	login := func(code string) map[string]string {
		w := call("/auth/telegram", "", telegramInput{Code: code})
		if w.Code != 200 {
			t.Fatal(w.Code, w.Body.String())
		}
		var out map[string]string
		json.Unmarshal(w.Body.Bytes(), &out)
		return out
	}
	alice := login(approved["code"])
	if w := call("/auth/telegram", "", telegramInput{Code: approved["code"]}); w.Code != 401 {
		t.Fatal("reused code", w.Code)
	}
	bobRequest := bridge("request", 200, 0, "")
	bob := login(bridge("approve", 200, 42, bobRequest["request"])["code"])
	if alice["budget"] == bob["budget"] {
		t.Fatal("shared budget")
	}
	if w := call("/auth/request", "", map[string]string{"email": "old@example.com"}); w.Code != 404 {
		t.Fatal("mail login enabled")
	}
	now = now.Add(61 * time.Second)
	again := login(bridge("request", 100, 0, "")["code"])
	if again["budget"] != alice["budget"] {
		t.Fatal("changed budget on repeat login")
	}
	code := bridge("request", 200, 0, "")["code"]
	bridge("revoke", 100, 42, request["request"])
	if w := call("/sync", alice["token"], map[string]any{"events": []any{}}); w.Code != 401 {
		t.Fatal("revoked session active", w.Code)
	}
	if w := call("/sync", again["token"], map[string]any{"events": []any{}}); w.Code != 401 {
		t.Fatal("second session active", w.Code)
	}
	if w := call("/sync", bob["token"], map[string]any{"events": []any{}}); w.Code != 200 {
		t.Fatal("other user revoked")
	}
	now = now.Add(11 * time.Minute)
	if w := call("/auth/telegram", "", telegramInput{Code: code}); w.Code != 401 {
		t.Fatal("expired code", w.Code)
	}
	newRequest := bridge("request", 100, 0, "")
	if w := call("/telegram/access", key, telegramInput{Action: "approve", TelegramID: 100, ActorID: 42, Request: request["request"]}); w.Code != 409 {
		t.Fatal("stale approval", w.Code)
	}
	bridge("reject", 100, 42, newRequest["request"])
}

func TestTelegramStorageFailureAndRateLimit(t *testing.T) {
	s, _ := openServer(filepath.Join(t.TempDir(), "state.json"), nil)
	key := strings.Repeat("b", 64)
	s.configureTelegram(key, "42")
	r := httptest.NewRequest("POST", "/telegram/access", strings.NewReader(`{"action":"request","telegramId":100}`))
	r.Header.Set("Authorization", "Bearer "+key)
	s.file = t.TempDir()
	w := httptest.NewRecorder()
	s.ServeHTTP(w, r)
	if w.Code != 500 || len(s.state.TelegramAccess) != 0 {
		t.Fatal("failed write mutated access")
	}
	for i := 0; i < 31; i++ {
		w = httptest.NewRecorder()
		s.ServeHTTP(w, httptest.NewRequest("POST", "/auth/telegram", strings.NewReader(`{"code":"invalid"}`)))
		expected := 401
		if i == 30 {
			expected = 429
		}
		if w.Code != expected {
			t.Fatal(i, w.Code)
		}
	}
}
