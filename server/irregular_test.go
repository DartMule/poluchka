package main

import (
	"encoding/json"
	"testing"
)

func TestIrregularPaymentValidation(t *testing.T) {
	event := func(id, kind, data string) Event {
		return Event{ID: id, Entity: id, Kind: kind, Data: json.RawMessage(data), Parents: []string{}}
	}
	base := []Event{
		event("card", "account", `{"name":"Карта","opening":100000}`),
		event("goal", "goal", `{"name":"Страховка","target":20000}`),
		event("fund", "contribution", `{"goal":"goal","amount":10000,"date":"2026-11-12"}`),
		event("yearly", "payment", `{"name":"Страховка","amount":20000,"date":"2026-11-15","monthly":false,"yearly":true,"goal":"goal"}`),
		event("payment:yearly:2026-11-15", "payment", `{"name":"Страховка","amount":15000,"date":"2026-11-16","monthly":false,"yearly":true,"goal":null,"template":"yearly","key":"yearly:2026-11-15"}`),
		event("paid:yearly:2026-11-15", "operation", `{"type":"expense","account":"card","amount":15000,"date":"2026-11-16","category":"Обязательные платежи","note":"","payment":"yearly:2026-11-15","goal":"goal","released":{"fund":10000}}`),
	}
	merged, err := mergeEvents(nil, base)
	if err != nil {
		t.Fatal(err)
	}
	if again, err := mergeEvents(merged, base); err != nil || len(again) != len(base) {
		t.Fatal("duplicate payment or release", err)
	}
	for _, tc := range []struct{ kind, data string }{
		{"payment", `{"name":"Ошибка","amount":20000,"date":"2026-11-15","monthly":true,"yearly":true}`},
		{"payment", `{"name":"Ошибка","amount":20000,"date":"2026-11-15","yearly":"yes"}`},
		{"payment", `{"name":"Ошибка","amount":20000,"date":"2026-11-15","goal":"card"}`},
		{"payment", `{"name":"Ошибка","amount":20000,"date":"2026-11-15","goal":"missing"}`},
		{"operation", `{"type":"expense","account":"card","amount":1000,"date":"2026-11-16","category":"Оплата","note":"","payment":"p","goal":"goal","released":{"fund":1001}}`},
		{"operation", `{"type":"expense","account":"card","amount":1000,"date":"2026-11-16","category":"Оплата","note":"","payment":"p","goal":"goal","released":{"fund":-1}}`},
		{"operation", `{"type":"expense","account":"card","amount":1000,"date":"2026-11-16","category":"Оплата","note":"","payment":"p","goal":"goal","released":{"fund":1.5}}`},
		{"operation", `{"type":"expense","account":"card","amount":1000,"date":"2026-11-16","category":"Оплата","note":"","payment":"p","goal":"goal"}`},
		{"operation", `{"type":"expense","account":"card","amount":1000,"date":"2026-11-16","category":"Оплата","note":"","released":{"fund":1000}}`},
		{"operation", `{"type":"income","account":"card","amount":1000,"date":"2026-11-16","category":"","note":"","payment":"p","goal":"goal","released":{"fund":1000}}`},
		{"operation", `{"type":"expense","account":"card","amount":1000,"date":"2026-11-16","category":"Оплата","note":"","goal":"goal","released":{"fund":1000}}`},
	} {
		if _, err := mergeEvents(merged, []Event{event("bad", tc.kind, tc.data)}); err == nil {
			t.Fatal("invalid reserve accepted", tc.data)
		}
	}
}
