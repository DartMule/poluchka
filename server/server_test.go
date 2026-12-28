package main

import (
	"bytes"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestLoginIsolationAndDurableSync(t *testing.T) {
	codes := map[string]string{}
	now := time.Date(2026, 11, 6, 12, 0, 0, 0, time.UTC)
	file := filepath.Join(t.TempDir(), "state.json")
	s, err := openServer(file, func(email, code string) error { codes[strings.ToLower(email)] = code; return nil })
	if err != nil {
		t.Fatal(err)
	}
	s.now = func() time.Time { return now }
	call := func(path, token string, body any) *httptest.ResponseRecorder {
		data, _ := json.Marshal(body)
		r := httptest.NewRequest(http.MethodPost, path, bytes.NewReader(data))
		r.RemoteAddr = "127.0.0.1:1234"
		if token != "" {
			r.Header.Set("Authorization", "Bearer "+token)
		}
		w := httptest.NewRecorder()
		s.ServeHTTP(w, r)
		return w
	}
	login := func(email string) map[string]string {
		if w := call("/auth/request", "", map[string]string{"email": email}); w.Code != 200 {
			t.Fatal(w.Body.String())
		}
		w := call("/auth/verify", "", map[string]string{"email": email, "code": codes[strings.ToLower(email)]})
		if w.Code != 200 {
			t.Fatal(w.Body.String())
		}
		var result map[string]string
		json.Unmarshal(w.Body.Bytes(), &result)
		return result
	}
	alice := login("alice@example.com")
	bob := login("bob@example.com")
	if alice["budget"] == bob["budget"] {
		t.Fatal("shared budgets")
	}
	if w := call("/auth/verify", "", map[string]string{"email": "alice@example.com", "code": codes["alice@example.com"]}); w.Code == 200 {
		t.Fatal("reused code")
	}
	event := map[string]any{"id": "v1", "entity": "account1", "kind": "account", "parents": []string{}, "data": map[string]any{"name": "Карта", "opening": 10001}}
	for i := 0; i < 2; i++ {
		w := call("/sync", alice["token"], map[string]any{"events": []any{event}})
		if w.Code != 200 || strings.Count(w.Body.String(), `"id":"v1"`) != 1 {
			t.Fatalf("idempotency: %s", w.Body.String())
		}
	}
	for _, cursor := range []string{syncCursor([]Event{{ID: "v1"}}), "1:stale"} {
		r := httptest.NewRequest("POST", "/sync", strings.NewReader(`{"events":[]}`))
		r.Header.Set("Authorization", "Bearer "+alice["token"])
		r.Header.Set("X-Sync-Cursor", cursor)
		w := httptest.NewRecorder()
		s.ServeHTTP(w, r)
		if w.Code != 200 || strings.Contains(w.Body.String(), "account1") != (cursor == "1:stale") {
			t.Fatal(w.Body.String())
		}
	}
	if w := call("/sync", bob["token"], map[string]any{"events": []any{}}); strings.Contains(w.Body.String(), "account1") {
		t.Fatal("data leak")
	}
	if w := call("/sync", "invalid", map[string]any{}); w.Code != 401 {
		t.Fatal("unauthenticated access")
	}
	now = now.Add(time.Minute)
	again := login("ALICE@example.com")
	if again["budget"] != alice["budget"] {
		t.Fatal("new budget on repeat login")
	}
	backup := filepath.Join(t.TempDir(), "backup.json")
	if err := s.backup(backup); err != nil {
		t.Fatal(err)
	}
	restored, err := openServer(backup, func(string, string) error { return nil })
	if err != nil {
		t.Fatal(err)
	}
	s = restored
	if w := call("/sync", alice["token"], map[string]any{"events": []any{event}}); w.Code != 200 || strings.Count(w.Body.String(), `"id":"v1"`) != 1 {
		t.Fatal("restore", w.Body.String())
	}
}

func TestCodeExpiryAndAttempts(t *testing.T) {
	code := ""
	now := time.Now()
	s, err := openServer(filepath.Join(t.TempDir(), "state.json"), func(_ string, c string) error { code = c; return nil })
	if err != nil {
		t.Fatal(err)
	}
	s.now = func() time.Time { return now }
	request := func(path, body string) int {
		w := httptest.NewRecorder()
		s.ServeHTTP(w, httptest.NewRequest("POST", path, strings.NewReader(body)))
		return w.Code
	}
	request("/auth/request", `{"email":"a@example.com"}`)
	now = now.Add(11 * time.Minute)
	if request("/auth/verify", `{"email":"a@example.com","code":"`+code+`"}`) == 200 {
		t.Fatal("expired")
	}
	request("/auth/request", `{"email":"a@example.com"}`)
	for i := 0; i < 6; i++ {
		request("/auth/verify", `{"email":"a@example.com","code":"wrong"}`)
	}
	if request("/auth/verify", `{"email":"a@example.com","code":"`+code+`"}`) == 200 {
		t.Fatal("unlimited attempts")
	}
}

func TestSyncRejectsInvalidFinancialData(t *testing.T) {
	code := ""
	s, err := openServer(filepath.Join(t.TempDir(), "state.json"), func(_, c string) error { code = c; return nil })
	if err != nil {
		t.Fatal(err)
	}
	call := func(path, token string, body any) *httptest.ResponseRecorder {
		data, _ := json.Marshal(body)
		r := httptest.NewRequest("POST", path, bytes.NewReader(data))
		r.Header.Set("Authorization", "Bearer "+token)
		w := httptest.NewRecorder()
		s.ServeHTTP(w, r)
		return w
	}
	call("/auth/request", "", map[string]string{"email": "schema@example.com"})
	auth := call("/auth/verify", "", map[string]string{"email": "schema@example.com", "code": code})
	var login map[string]string
	json.Unmarshal(auth.Body.Bytes(), &login)
	for _, data := range []map[string]any{{}, {"name": "Карта", "opening": "oops"}, {"name": "Карта", "opening": 1.5}, {"name": "Карта", "opening": 9000000000001}} {
		event := map[string]any{"id": "invalid", "entity": "account", "kind": "account", "parents": []string{}, "data": data}
		if w := call("/sync", login["token"], map[string]any{"events": []any{event}}); w.Code != 409 {
			t.Fatalf("invalid data accepted: %s", w.Body.String())
		}
	}
	good := map[string]any{"id": "good", "entity": "card", "kind": "account", "parents": []string{}, "data": map[string]any{"name": "Карта", "opening": 0}}
	if w := call("/sync", login["token"], map[string]any{"events": []any{good}}); w.Code != 200 {
		t.Fatal(w.Body.String())
	}
	badTo := map[string]any{"id": "bad-to", "entity": "income", "kind": "operation", "parents": []string{}, "data": map[string]any{"type": "income", "account": "card", "amount": 100, "category": "", "note": "", "date": "2026-11-06", "to": 42}}
	if w := call("/sync", login["token"], map[string]any{"events": []any{badTo}}); w.Code != 409 {
		t.Fatal("non-transfer recipient accepted")
	}
	poison := map[string]any{"id": "poison", "entity": "settings", "kind": "account", "parents": []string{}, "data": map[string]any{"name": "x", "opening": 0}}
	if w := call("/sync", login["token"], map[string]any{"events": []any{poison}}); w.Code != 409 {
		t.Fatal("reserved ID accepted")
	}
	if w := call("/sync", login["token"], map[string]any{"budget": "someone-else", "events": []any{}}); w.Code != 400 {
		t.Fatal("budget override accepted")
	}
	w := call("/sync", login["token"], map[string]any{"events": []any{}})
	if strings.Contains(w.Body.String(), "invalid") {
		t.Fatal("rejected event persisted")
	}
}

func TestSlowBodyDoesNotLockOtherBudgets(t *testing.T) {
	s, err := openServer(filepath.Join(t.TempDir(), "state.json"), func(string, string) error { return nil })
	if err != nil {
		t.Fatal(err)
	}
	body := &waitingBody{started: make(chan struct{}), release: make(chan struct{})}
	done := make(chan struct{})
	go func() {
		s.ServeHTTP(httptest.NewRecorder(), httptest.NewRequest("POST", "/auth/request", body))
		close(done)
	}()
	<-body.started
	other := make(chan struct{})
	go func() {
		s.ServeHTTP(httptest.NewRecorder(), httptest.NewRequest("POST", "/auth/request", strings.NewReader(`{"email":"invalid"}`)))
		close(other)
	}()
	select {
	case <-other:
	case <-time.After(time.Second):
		close(body.release)
		t.Fatal("slow unauthenticated body locked server")
	}
	close(body.release)
	<-done
}

type waitingBody struct{ started, release chan struct{} }

func (b *waitingBody) Read(_ []byte) (int, error) {
	select {
	case <-b.started:
	default:
		close(b.started)
	}
	<-b.release
	return 0, io.EOF
}

func TestRestorePreservesFinancialGraphAndExistingDeviceQueue(t *testing.T) {
	codes := map[string]string{}
	send := func(email, code string) error { codes[email] = code; return nil }
	s, err := openServer(filepath.Join(t.TempDir(), "state.json"), send)
	if err != nil {
		t.Fatal(err)
	}
	call := func(path, token string, body any) map[string]any {
		data, _ := json.Marshal(body)
		r := httptest.NewRequest("POST", path, bytes.NewReader(data))
		r.Header.Set("Authorization", "Bearer "+token)
		w := httptest.NewRecorder()
		s.ServeHTTP(w, r)
		if w.Code != 200 {
			t.Fatalf("%s: %d %s", path, w.Code, w.Body.String())
		}
		var result map[string]any
		json.Unmarshal(w.Body.Bytes(), &result)
		return result
	}
	login := func(email string) map[string]any {
		call("/auth/request", "", map[string]string{"email": email})
		return call("/auth/verify", "", map[string]string{"email": email, "code": codes[email]})
	}
	alice := login("restore@example.com")
	bob := login("other@example.com")
	event := func(id, entity, kind string, parents []string, data map[string]any) map[string]any {
		return map[string]any{"id": id, "entity": entity, "kind": kind, "parents": parents, "data": data}
	}
	operation := func(amount int) map[string]any {
		return map[string]any{"type": "expense", "account": "card", "amount": amount, "date": "2026-11-06", "category": "Еда", "note": ""}
	}
	events := []any{
		event("a1", "card", "account", []string{}, map[string]any{"name": "Карта", "opening": 100000}),
		event("job1", "job", "incomeSource", []string{}, map[string]any{"name": "Работа"}),
		event("rule1", "rule:job:salary:2026-11-01", "incomeRule", []string{}, incomeRuleFixture()),
		event("absence1", "absence", "incomeAbsence", []string{}, map[string]any{"source": "job", "type": "vacation", "start": "2026-11-01", "end": "2026-11-05", "cancelled": false}),
		event("earned1", "earned:job:salary:2026-11:20", "expected", []string{}, map[string]any{"amount": 52200, "date": "2026-11-20", "source": "job", "target": "salary", "period": "2026-11", "day": 20, "rule": "rule:job:salary:2026-11-01", "ruleVersion": "rule1", "confirmed": false, "manual": false, "suppressed": false, "calculation": "Расчёт по правилам"}),
		event("g1", "goal", "goal", []string{}, map[string]any{"name": "Поездка", "target": 200000}),
		event("bg1", "buffer-goal", "goal", []string{}, map[string]any{"name": "Подушка", "target": 20000}),
		event("settings1", "settings", "settings", []string{}, map[string]any{"bufferTarget": 20000, "bufferGoal": "buffer-goal"}),
		event("c1", "topup", "contribution", []string{}, map[string]any{"goal": "goal", "amount": 5000, "date": "2026-11-06"}),
		event("p1", "plan:2026-11", "plan", []string{}, map[string]any{"month": "2026-11", "total": 40000, "limits": map[string]int{"Еда": 20000}}),
		event("e1", "salary", "expected", []string{}, map[string]any{"amount": 100000, "date": "2026-11-15"}),
		event("i1", "salary-part", "operation", []string{}, map[string]any{"type": "income", "account": "card", "amount": 40000, "date": "2026-11-06", "category": "", "note": "", "expected": "salary"}),
		event("e2", "salary", "expected", []string{"e1"}, map[string]any{"amount": 100000, "date": "2026-11-15", "closed": true}),
		event("m1", "rent", "payment", []string{}, map[string]any{"name": "Связь", "amount": 10000, "date": "2026-11-10", "monthly": false, "yearly": true, "goal": "goal"}),
		event("paid1", "paid:rent:2026-11-10", "operation", []string{}, map[string]any{"type": "expense", "account": "card", "amount": 10000, "date": "2026-11-10", "category": "Обязательные платежи", "note": "", "payment": "rent:2026-11-10", "goal": "goal", "released": map[string]int{"topup": 5000}}),
		event("o1", "expense", "operation", []string{}, operation(1000)),
		event("o2", "expense", "operation", []string{"o1"}, operation(2000)),
		event("o3", "expense", "operation", []string{"o1"}, operation(3000)),
		event("refund1", "returned", "operation", []string{}, map[string]any{"type": "refund", "account": "card", "amount": 500, "date": "2026-11-06", "category": "", "note": "", "allocations": map[string]int{"expense": 500}}),
		event("compensation1", "compensation", "operation", []string{}, map[string]any{"type": "reimbursement", "account": "card", "amount": 1000, "date": "2026-11-06", "category": "", "note": "", "allocations": map[string]int{"expense": 300, "paid:rent:2026-11-10": 700}}),
		event("refund2", "returned", "operation", []string{"refund1"}, map[string]any{"type": "refund", "account": "card", "amount": 500, "date": "2026-11-06", "category": "", "note": "", "allocations": map[string]int{"expense": 500}, "cancelled": true}),
		event("f1", "fresh", "freshness", []string{}, map[string]any{"date": "2026-11-06", "signature": "o2"}),
		event("r1", "review:2026-11-02", "review", []string{}, map[string]any{"week": "2026-11-02", "completed": "2026-11-06"}),
	}
	token := alice["token"].(string)
	call("/sync", token, map[string]any{"events": events})
	backup := filepath.Join(t.TempDir(), "backup.json")
	if err := s.backup(backup); err != nil {
		t.Fatal(err)
	}
	acknowledged := event("after-backup", "after", "operation", []string{}, operation(500))
	queued := event("queued", "queued-expense", "operation", []string{}, operation(600))
	call("/sync", token, map[string]any{"events": []any{acknowledged}})
	s, err = openServer(backup, send)
	if err != nil {
		t.Fatal(err)
	}
	restored := login("restore@example.com")
	if restored["budget"] != alice["budget"] {
		t.Fatal("budget lost")
	}
	all := append(events, acknowledged, queued)
	for i := 0; i < 2; i++ {
		result := call("/sync", token, map[string]any{"events": all})
		if len(result["events"].([]any)) != 25 {
			t.Fatal("duplicate or lost events", result)
		}
		for _, raw := range result["events"].([]any) {
			e := raw.(map[string]any)
			data := e["data"].(map[string]any)
			if e["id"] == "i1" && data["expected"] != "salary" {
				t.Fatal("income link lost after restore")
			}
			if e["id"] == "e2" && data["closed"] != true {
				t.Fatal("expected closure lost after restore")
			}
			if e["id"] == "m1" && (data["yearly"] != true || data["goal"] != "goal") {
				t.Fatal("annual payment goal lost after restore")
			}
			if e["id"] == "paid1" && (data["goal"] != "goal" || data["released"].(map[string]any)["topup"] != float64(5000)) {
				t.Fatal("released reserve lost after restore")
			}
			if e["id"] == "compensation1" && data["allocations"].(map[string]any)["expense"] != float64(300) {
				t.Fatal("reimbursement allocations lost after restore")
			}
			if e["id"] == "refund2" && data["cancelled"] != true {
				t.Fatal("receipt cancellation lost after restore")
			}
			if e["id"] == "settings1" && (data["bufferTarget"] != float64(20000) || data["bufferGoal"] != "buffer-goal") {
				t.Fatal("buffer settings lost after restore")
			}
			if e["id"] == "earned1" && (data["source"] != "job" || data["confirmed"] != false || data["ruleVersion"] != "rule1") {
				t.Fatal("income planning links lost after restore")
			}
		}
	}
	result := call("/sync", bob["token"].(string), map[string]any{"events": []any{}})
	if len(result["events"].([]any)) != 0 {
		t.Fatal("budget isolation lost after restore")
	}
}
