package main

import (
	"encoding/json"
	"testing"
)

func TestEventExpenseLinks(t *testing.T) {
	event := func(id, kind string, data map[string]any) Event {
		raw, _ := json.Marshal(data)
		return Event{ID: id, Entity: id, Kind: kind, Parents: []string{}, Data: raw}
	}
	source := event("source", "incomeSource", map[string]any{"name": "Работа"})
	absence := event("absence", "incomeAbsence", map[string]any{"source": "source", "type": "sick", "start": "2026-11-01", "end": "2026-11-03"})
	expected := event("compensation", "expected", map[string]any{"amount": 1000, "date": "2026-11-20", "confirmed": false})
	link := event("link", "eventLink", map[string]any{"event": "absence", "record": "compensation", "label": "Страховая"})
	link.Entity = "eventlink:compensation"
	base, err := mergeEvents(nil, []Event{source, absence, expected, link})
	if err != nil {
		t.Fatal(err)
	}
	if again, err := mergeEvents(base, []Event{source, absence, expected, link}); err != nil || len(again) != 4 {
		t.Fatal("repeat", err)
	}
	account := event("account", "account", map[string]any{"name": "Карта", "opening": 0})
	expense := event("expense", "operation", map[string]any{"type": "expense", "account": "account", "amount": 1000, "date": "2026-11-10", "category": "Лекарства", "note": ""})
	expenseLink := event("expenseLink", "eventLink", map[string]any{"event": "absence", "record": "expense", "label": "Лекарства"})
	expenseLink.Entity = "eventlink:expense"
	withExpense, err := mergeEvents(base, []Event{account, expense, expenseLink})
	if err != nil {
		t.Fatal(err)
	}
	corrected := event("corrected", "operation", map[string]any{"type": "income", "account": "account", "amount": 1000, "date": "2026-11-10", "category": "", "note": "Исправлен тип"})
	corrected.Entity = "expense"
	corrected.Parents = []string{expense.ID}
	correctedGraph, err := mergeEvents(withExpense, []Event{corrected})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := mergeEvents(nil, correctedGraph); err != nil {
		t.Fatal("restore corrected linked operation", err)
	}

	bad := event("bad", "eventLink", map[string]any{"event": "absence", "record": "source", "label": ""})
	bad.Entity = "eventlink:source"
	if _, err := mergeEvents(base, []Event{bad}); err == nil {
		t.Fatal("invalid record accepted")
	}
}
