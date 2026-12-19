package main

import (
	"encoding/json"
	"testing"
)

func TestAccountTypes(t *testing.T) {
	for data, want := range map[string]bool{
		`{"name":"Карта","opening":0}`:                                      true,
		`{"name":"Кошелёк","opening":0,"cash":true}`:                        true,
		`{"name":"Банк","opening":100,"cash":false,"savingType":"savings"}`: true,
		`{"name":"Банк","opening":100,"savingType":"deposit"}`:              true,
		`{"name":"Банк","opening":100,"cash":true,"savingType":"deposit"}`:  false,
		`{"name":"Банк","opening":100,"savingType":"other"}`:                false,
		`{"name":"Банк","opening":100,"savingType":null}`:                   false,
	} {
		e := Event{ID: "v1", Entity: "bank", Kind: "account", Data: json.RawMessage(data)}
		if err := validateEvent(e, nil, nil); (err == nil) != want {
			t.Errorf("%s: %v", data, err)
		}
	}
}

func TestInterest(t *testing.T) {
	terms := map[string]any{"rate": 1200, "start": "2026-01-01", "end": "2027-01-01", "day": 31, "target": "card", "payout": "monthly", "minimum": false, "topUp": true, "withdraw": false}
	data := map[string]any{"name": "Банк", "opening": 100, "savingType": "deposit", "interest": terms}
	check := func(want bool) {
		t.Helper()
		raw, _ := json.Marshal(data)
		err := validateEvent(Event{ID: "v", Entity: "bank", Kind: "account", Data: raw}, map[string]string{"card": "account", "bank": "account"}, nil)
		if (err == nil) != want {
			t.Fatalf("%s: %v", raw, err)
		}
	}
	check(true)
	for key, value := range map[string]any{"rate": 0, "start": "2026-02-29", "end": "2025-12-01", "day": 32, "target": "bank", "payout": "weekly", "minimum": true, "topUp": 1, "withdraw": nil} {
		old := terms[key]
		terms[key] = value
		check(false)
		terms[key] = old
	}
	delete(terms, "end")
	check(false)
	data["savingType"] = "savings"
	terms["minimum"] = true
	check(true)
	terms["extra"] = true
	check(false)
}
