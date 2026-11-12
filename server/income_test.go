package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"strings"
	"testing"
)

func incomeRuleFixture() map[string]any {
	effect := func() map[string]any {
		return map[string]any{"mode": "none", "basis": "gross", "calendar": "working", "rate": 10000, "amount": 0}
	}
	return map[string]any{"source": "job", "target": "salary", "from": "2026-11-01", "amount": 100000, "gross": true, "deduction": 1300,
		"offset": 0, "rounding": "nearest", "shift": "none", "confirmed": false, "payments": map[string]any{"5": 4000, "20": 6000},
		"weekdays": []int{1, 2, 3, 4, 5}, "holidays": []string{}, "workdays": []string{}, "effects": map[string]any{"vacation": effect(), "sick": effect()}}
}
func TestIncomePlanningSchema(t *testing.T) {
	event := func(id, entity, kind string, data map[string]any) Event {
		raw, err := json.Marshal(data)
		if err != nil {
			t.Fatal(err)
		}
		return Event{ID: id, Entity: entity, Kind: kind, Parents: []string{}, Data: raw}
	}
	source := event("job1", "job", "incomeSource", map[string]any{"name": "Работа"})
	rule := event("rule1", "rule:job:salary:2026-11-01", "incomeRule", incomeRuleFixture())
	base, err := mergeEvents(nil, []Event{source, rule})
	if err != nil {
		t.Fatal(err)
	}
	for key, value := range map[string]any{
		"amount": 1.5, "deduction": 10001, "offset": -1, "from": "2026-11-15", "source": "missing", "target": "other",
		"bonusBasis": "cycle", "bonusRate": 10001, "factor": -1, "enabled": "yes",
		"weekdays": []int{1, 1}, "confirmed": "yes", "payments": map[string]int{"5": 5000},
		"effects":  map[string]any{"salary": map[string]any{}, "sick": map[string]any{}},
		"holidays": []string{"2026-02-30"}, "shift": "invalid", "gross": "yes",
	} {
		data := incomeRuleFixture()
		data[key] = value
		bad := event("bad", "rule:job:salary:2026-11-01", "incomeRule", data)
		bad.Parents = []string{"rule1"}
		if _, err := mergeEvents(base, []Event{bad}); err == nil {
			t.Fatal("invalid income rule accepted", key)
		}
	}
	absence := event("absence1", "absence", "incomeAbsence", map[string]any{"source": "job", "type": "vacation", "start": "2026-11-01", "end": "2026-11-05", "cancelled": false})
	generated := func(amount int, suppressed bool) map[string]any {
		return map[string]any{"amount": amount, "date": "2026-11-20", "source": "job", "target": "salary", "period": "2026-11", "day": 20,
			"rule": rule.Entity, "ruleVersion": "rule1", "confirmed": false, "manual": false, "suppressed": suppressed, "calculation": "Расчёт"}
	}
	longCalculation := generated(0, true)
	longCalculation["calculation"] = strings.Repeat("Расчёт;", 800)
	expected := event("expected1", "earned:job:salary:2026-11:20", "expected", longCalculation)
	merged, err := mergeEvents(base, []Event{absence, expected})
	if err != nil {
		t.Fatal(err)
	}
	if again, err := mergeEvents(merged, []Event{source, rule, absence, expected}); err != nil || len(again) != 4 {
		t.Fatal("idempotency", err)
	}
	for i, change := range []map[string]any{{"amount": 0, "suppressed": false}, {"source": 42}, {"day": 32}, {"rule": "missing"}, {"period": "2026-13"}, {"target": "annual"}, {"confirmed": "yes"}, {"calculation": strings.Repeat("x", 32001)}} {
		data := generated(1000, false)
		for k, v := range change {
			data[k] = v
		}
		bad := event(fmt.Sprint("invalid", i), expected.Entity, "expected", data)
		bad.Parents = []string{"expected1"}
		if _, err := mergeEvents(merged, []Event{bad}); err == nil {
			t.Fatal("invalid generated expectation accepted", change)
		}
	}
}

func TestAbsenceBenefitSchema(t *testing.T) {
	fixture := func(kind string, data map[string]any) Event {
		raw, _ := json.Marshal(data)
		return Event{ID: kind, Entity: kind, Kind: kind, Parents: []string{}, Data: raw}
	}
	source := fixture("incomeSource", map[string]any{"name": "Работа"})
	benefit := map[string]any{"paid": true, "confirmed": false, "amount": 0, "daily": 1000, "date": "2026-12-20", "excluded": []string{"2027-01-01"}}
	absence := fixture("incomeAbsence", map[string]any{"source": source.Entity, "type": "vacation", "start": "2026-12-28", "end": "2027-01-04", "benefit": benefit})
	expected := fixture("expected", map[string]any{"absence": absence.Entity, "part": 0, "amount": 7000, "date": "2026-12-20", "confirmed": false, "manual": false, "suppressed": false, "calculation": "Отпускные"})
	expected.Entity = "absencepay:" + absence.Entity + ":0"
	base, err := mergeEvents(nil, []Event{source, absence, expected})
	if err != nil {
		t.Fatal(err)
	}
	if again, err := mergeEvents(base, []Event{source, absence, expected}); err != nil || len(again) != 3 {
		t.Fatal("repeat", err)
	}
	for key, value := range map[string]any{"daily": -1, "amount": 100, "date": "2026-02-30", "excluded": []string{"2026-01-01"}, "confirmed": "yes"} {
		bad := map[string]any{}
		for k, v := range benefit {
			bad[k] = v
		}
		bad[key] = value
		e := fixture("incomeAbsence", map[string]any{"source": source.Entity, "type": "vacation", "start": "2026-12-28", "end": "2027-01-04", "benefit": bad})
		e.ID = "bad"
		e.Parents = []string{absence.ID}
		if _, err := mergeEvents(base, []Event{e}); err == nil {
			t.Fatal("invalid benefit", key)
		}
	}
}

func TestSickBenefitParts(t *testing.T) {
	d := map[string]any{"paid": true, "confirmed": true, "amount": 0, "daily": 1000, "date": "2027-01-10", "excluded": []string{}, "rate": 6000, "minimum": 2000, "maximum": 5000, "provisional": true, "parts": []map[string]any{{"date": "2027-01-10", "amount": 1000}, {"date": "2027-01-20", "amount": 0}}}
	valid := func() bool {
		raw, _ := json.Marshal(d)
		var decoded any
		decoder := json.NewDecoder(bytes.NewReader(raw))
		decoder.UseNumber()
		_ = decoder.Decode(&decoded)
		return validateAbsenceBenefit(decoded, "2026-12-30", "2027-01-03")
	}
	if !valid() {
		t.Fatal("valid sick parts rejected")
	}
	for key, value := range map[string]any{"rate": 10001, "minimum": 6000, "parts": []map[string]any{{"date": "2027-01-10", "amount": 4000}}, "provisional": "yes"} {
		before := d[key]
		d[key] = value
		if valid() {
			t.Fatal("invalid accepted", key)
		}
		d[key] = before
	}
}

func TestEmploymentSchema(t *testing.T) {
	event := func(id, entity, kind string, d map[string]any) Event {
		raw, _ := json.Marshal(d)
		return Event{ID: id, Entity: entity, Kind: kind, Parents: []string{}, Data: raw}
	}
	source := event("source", "job", "incomeSource", map[string]any{"name": "Работа", "start": "2026-11-16", "end": "2027-01-15"})
	d := incomeRuleFixture()
	d["from"] = "2026-11-16"
	d["proration"] = "working"
	d["fraction"] = 5000
	d["prorateEmployment"] = true
	d["employmentCalendar"] = "calendar"
	effects := d["effects"].(map[string]any)
	effects["unpaid"] = map[string]any{"mode": "proportional", "basis": "gross", "calendar": "working", "rate": 10000, "amount": 0}
	rule := event("rule", "rule:job:salary:2026-11-16", "incomeRule", d)
	absence := event("absence", "absence", "incomeAbsence", map[string]any{"source": "job", "type": "unpaid", "start": "2026-11-20", "end": "2026-11-21"})
	base, err := mergeEvents(nil, []Event{source, rule, absence})
	if err != nil {
		t.Fatal(err)
	}
	for key, value := range map[string]any{"proration": "invalid", "fraction": 10001, "prorateEmployment": "yes", "employmentCalendar": "invalid"} {
		before := d[key]
		d[key] = value
		bad := event("bad", rule.Entity, "incomeRule", d)
		bad.Parents = []string{rule.ID}
		if _, err := mergeEvents(base, []Event{bad}); err == nil {
			t.Fatal("invalid rule accepted", key)
		}
		d[key] = before
	}
	badSource := event("badSource", "job", "incomeSource", map[string]any{"name": "Работа", "start": "2027-01-16", "end": "2027-01-15"})
	badSource.Parents = []string{source.ID}
	if _, err := mergeEvents(base, []Event{badSource}); err == nil {
		t.Fatal("reversed employment accepted")
	}
}
