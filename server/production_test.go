package main

import (
	"fmt"
	"net"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
)

func TestProxyRateLimit(t *testing.T) {
	s, err := openServer(filepath.Join(t.TempDir(), "state.json"), func(string, string) error { return nil })
	if err != nil {
		t.Fatal(err)
	}
	s.trustedProxy = net.ParseIP("172.30.79.2")
	request := func(remote, forwarded string, i int) int {
		r := httptest.NewRequest("POST", "/auth/request", strings.NewReader(fmt.Sprintf(`{"email":"user%d@example.com"}`, i)))
		r.RemoteAddr = remote
		r.Header.Set("X-Forwarded-For", forwarded)
		w := httptest.NewRecorder()
		s.ServeHTTP(w, r)
		return w.Code
	}
	for i := 0; i < 30; i++ {
		if code := request("172.30.79.2:1234", "203.0.113.1", i); code != 200 {
			t.Fatal("proxy request rejected", code)
		}
	}
	if code := request("172.30.79.2:1234", "203.0.113.1", 30); code != 429 {
		t.Fatal("client limit bypassed", code)
	}
	if code := request("172.30.79.2:1234", "203.0.113.2", 31); code != 200 {
		t.Fatal("independent client blocked", code)
	}
	for i := 0; i < 30; i++ {
		if code := request("198.51.100.1:1234", fmt.Sprintf("203.0.113.%d", i+10), i+100); code != 200 {
			t.Fatal("direct request rejected", code)
		}
	}
	if code := request("198.51.100.1:1234", "203.0.113.200", 200); code != 429 {
		t.Fatal("untrusted header bypassed rate limit", code)
	}
	for _, forwarded := range []string{"", "invalid", "203.0.113.1, 203.0.113.2"} {
		if code := request("172.30.79.2:1234", forwarded, 300); code != 400 {
			t.Fatal("invalid forwarded address accepted", code)
		}
	}
}

func TestHealthAndTestRoutes(t *testing.T) {
	s, err := openServer(filepath.Join(t.TempDir(), "state.json"), nil)
	if err != nil {
		t.Fatal(err)
	}
	w := httptest.NewRecorder()
	s.ServeHTTP(w, httptest.NewRequest("GET", "/healthz", nil))
	if w.Code != 200 || strings.TrimSpace(w.Body.String()) != `{"status":"ok"}` {
		t.Fatal("health probe", w.Code, w.Body.String())
	}
	for _, path := range []string{"/test-mail", "/test-network"} {
		w := httptest.NewRecorder()
		s.ServeHTTP(w, httptest.NewRequest("POST", path, strings.NewReader(`{}`)))
		if w.Code != 404 {
			t.Fatal("test route available", path, w.Code)
		}
	}
	if len(s.state.Users) != 0 || len(s.state.Sessions) != 0 {
		t.Fatal("new server contains sample data")
	}
}
