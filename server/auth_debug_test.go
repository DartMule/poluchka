//go:build debug

package main

import (
	"encoding/json"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
)

func TestDebugSignIn(t *testing.T) {
	s, err := openServer(filepath.Join(t.TempDir(), "debug.json"), func(string, string) error {
		t.Fatal("debug sign-in sent mail")
		return nil
	})
	if err != nil {
		t.Fatal(err)
	}
	call := func(path, remote, body, token string) *httptest.ResponseRecorder {
		r := httptest.NewRequest("POST", path, strings.NewReader(body))
		r.RemoteAddr = remote
		r.Header.Set("Authorization", "Bearer "+token)
		w := httptest.NewRecorder()
		s.ServeHTTP(w, r)
		return w
	}
	login := func(email string) map[string]string {
		w := call("/auth/debug", "127.0.0.1:1234", `{"email":"`+email+`"}`, "")
		if w.Code != 200 {
			t.Fatal(w.Code, w.Body.String())
		}
		var auth map[string]string
		if err := json.Unmarshal(w.Body.Bytes(), &auth); err != nil {
			t.Fatal(err)
		}
		return auth
	}
	alice := login("debug@example.com")
	again := login("DEBUG@example.com")
	bob := login("other@example.com")
	if alice["budget"] != again["budget"] || alice["budget"] == bob["budget"] {
		t.Fatal("debug budgets are not stable and isolated")
	}
	if w := call("/sync", "127.0.0.1:1234", `{"events":[]}`, alice["token"]); w.Code != 200 {
		t.Fatal("debug token cannot sync", w.Body.String())
	}
	for _, remote := range []string{"192.0.2.1:1234", "invalid"} {
		if w := call("/auth/debug", remote, `{"email":"debug@example.com"}`, ""); w.Code != 404 {
			t.Fatal("non-local debug sign-in accepted")
		}
	}
	if w := call("/auth/debug", "127.0.0.1:1234", `{"email":"invalid"}`, ""); w.Code != 400 {
		t.Fatal("invalid debug identity accepted")
	}
	if w := call("/auth/verify", "127.0.0.1:1234", `{"email":"debug@example.com","code":""}`, ""); w.Code != 401 {
		t.Fatal("normal mail verification was bypassed")
	}
	restored, err := openServer(s.file, nil)
	if err != nil {
		t.Fatal(err)
	}
	if restored.state.Users["debug@example.com"].Budget != alice["budget"] {
		t.Fatal("debug budget lost on restart")
	}
}
