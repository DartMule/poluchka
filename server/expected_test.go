package main

import (
	"encoding/json"
	"testing"
)

func TestExpectedIncomeLinks(t *testing.T) {
	event := func(id, entity, kind, data string, parents ...string) Event {
		return Event{ID: id, Entity: entity, Kind: kind, Data: json.RawMessage(data), Parents: parents}
	}
	base := []Event{
		event("a1", "card", "account", `{"name":"Карта","opening":0}`),
		event("e1", "salary", "expected", `{"amount":10000,"date":"2026-11-15"}`),
		event("i1", "first", "operation", `{"type":"income","account":"card","amount":4000,"date":"2026-11-12","category":"","note":"","expected":"salary"}`),
		event("i2", "second", "operation", `{"type":"income","account":"card","amount":3000,"date":"2026-11-13","category":"","note":"","expected":"salary"}`),
		event("e2", "salary", "expected", `{"amount":10000,"date":"2026-11-16","closed":true}`, "e1"),
		event("i3", "first", "operation", `{"type":"income","account":"card","amount":5000,"date":"2026-11-12","category":"","note":"","expected":"salary"}`, "i1"),
		event("i4", "second", "operation", `{"type":"income","account":"card","amount":3000,"date":"2026-11-13","category":"","note":""}`, "i2"),
	}
	merged, err := mergeEvents(nil, base)
	if err != nil {
		t.Fatal(err)
	}
	merged, err = mergeEvents(merged, base)
	if err != nil || len(merged) != len(base) {
		t.Fatal("duplicate or lost events", err)
	}
	for _, data := range []string{
		`{"type":"income","account":"card","amount":100,"date":"2026-11-12","category":"","note":"","expected":"missing"}`,
		`{"type":"income","account":"card","amount":100,"date":"2026-11-12","category":"","note":"","expected":"card"}`,
		`{"type":"expense","account":"card","amount":100,"date":"2026-11-12","category":"Еда","note":"","expected":"salary"}`,
		`{"type":"income","account":"card","amount":100,"date":"2026-11-12","category":"","note":"","expected":null}`,
	} {
		if _, err := mergeEvents(merged, []Event{event("bad", "bad", "operation", data)}); err == nil {
			t.Fatal("invalid expected link accepted", data)
		}
	}
	if _, err := mergeEvents(merged, []Event{event("bad", "other", "expected", `{"amount":100,"date":"2026-11-15","closed":"yes"}`)}); err == nil {
		t.Fatal("invalid closure accepted")
	}
}
