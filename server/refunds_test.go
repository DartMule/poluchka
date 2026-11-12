package main

import (
	"encoding/json"
	"testing"
)

func TestRefundAndReimbursementSchema(t *testing.T) {
	event := func(id, kind, data string) Event {
		return Event{ID: id, Entity: id, Kind: kind, Parents: []string{}, Data: json.RawMessage(data)}
	}
	base := []Event{
		event("card", "account", `{"name":"Карта","opening":100000}`),
		event("food", "operation", `{"type":"expense","account":"card","amount":10000,"date":"2026-11-01","category":"Еда","note":""}`),
		event("health", "operation", `{"type":"expense","account":"card","amount":6000,"date":"2026-11-01","category":"Здоровье","note":""}`),
		event("income", "operation", `{"type":"income","account":"card","amount":1000,"date":"2026-11-01","category":"","note":""}`),
		event("expected", "expected", `{"amount":6000,"date":"2026-11-15"}`),
		event("refund", "operation", `{"type":"refund","account":"card","amount":2000,"date":"2026-11-12","category":"","note":"","allocations":{"food":2000},"expected":"expected"}`),
		event("compensation", "operation", `{"type":"reimbursement","account":"card","amount":4000,"date":"2026-11-12","category":"","note":"Работодатель","allocations":{"food":1000,"health":3000},"expected":"expected"}`),
	}
	merged, err := mergeEvents(nil, base)
	if err != nil {
		t.Fatal(err)
	}
	cancelled := event("refund-cancelled", "operation", `{"type":"refund","account":"card","amount":2000,"date":"2026-11-12","category":"","note":"","allocations":{"food":2000},"expected":"expected","cancelled":true}`)
	cancelled.Entity = "refund"
	cancelled.Parents = []string{"refund"}
	merged, err = mergeEvents(merged, []Event{cancelled})
	if err != nil {
		t.Fatal(err)
	}
	if again, err := mergeEvents(merged, append(base, cancelled)); err != nil || len(again) != len(merged) {
		t.Fatal("duplicate or missing receipt", err)
	}
	for _, data := range []string{
		`{"type":"refund","account":"card","amount":2000,"date":"2026-11-12","category":"","note":"","allocations":{}}`,
		`{"type":"refund","account":"card","amount":2000,"date":"2026-11-12","category":"","note":"","allocations":{"food":1000,"health":1000}}`,
		`{"type":"refund","account":"card","amount":2000,"date":"2026-11-12","category":"","note":"","allocations":{"food":1999}}`,
		`{"type":"refund","account":"card","amount":2000,"date":"2026-11-12","category":"","note":"","allocations":{"food":2001}}`,
		`{"type":"refund","account":"card","amount":2000,"date":"2026-11-12","category":"","note":"","allocations":{"food":1.5}}`,
		`{"type":"refund","account":"card","amount":2000,"date":"2026-11-12","category":"","note":"","allocations":{"income":2000}}`,
		`{"type":"refund","account":"card","amount":2000,"date":"2026-11-12","category":"","note":"","allocations":{"card":2000}}`,
		`{"type":"refund","account":"card","amount":2000,"date":"2026-11-12","category":"","note":"","allocations":{"missing":2000}}`,
		`{"type":"refund","account":"card","amount":2000,"date":"2026-11-12","category":"","note":"","allocations":{"food":2000},"cancelled":"yes"}`,
		`{"type":"income","account":"card","amount":2000,"date":"2026-11-12","category":"","note":"","allocations":{"food":2000}}`,
		`{"type":"refund","account":"card","amount":2000,"date":"2026-11-12","category":"","note":"","allocations":{"food":2000},"payment":"p"}`,
	} {
		if _, err := mergeEvents(merged, []Event{event("bad", "operation", data)}); err == nil {
			t.Fatal("invalid receipt accepted", data)
		}
	}
}
