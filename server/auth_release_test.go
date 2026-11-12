//go:build !debug

package main

import (
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
)

func TestReleaseRejectsDebugSignIn(t *testing.T) {
	s, err := openServer(filepath.Join(t.TempDir(), "state.json"), nil)
	if err != nil {
		t.Fatal(err)
	}
	r := httptest.NewRequest("POST", "/auth/debug", strings.NewReader(`{"email":"debug@example.com"}`))
	r.RemoteAddr = "127.0.0.1:1234"
	w := httptest.NewRecorder()
	s.ServeHTTP(w, r)
	if w.Code != 404 || len(s.state.Users) != 0 || len(s.state.Sessions) != 0 {
		t.Fatal("debug sign-in available in release", w.Code)
	}
}
