package main

import (
	"encoding/json"
	"fmt"
	"time"
)

func incomeInteger(raw any, low, high int64) (int64, bool) {
	n, ok := raw.(json.Number)
	if !ok {
		return 0, false
	}
	value, err := n.Int64()
	return value, err == nil && value >= low && value <= high
}
func incomePeriodStart(target string, date time.Time) bool {
	return date.Day() == 1 && (target == "salary" || target == "quarterly" && (date.Month()-1)%3 == 0 || target == "annual" && date.Month() == 1)
}
func incomeDates(raw any) (map[string]bool, bool) {
	list, ok := raw.([]any)
	if !ok || len(list) > 730 {
		return nil, false
	}
	result := map[string]bool{}
	for _, item := range list {
		text, ok := item.(string)
		date, err := time.Parse("2006-01-02", text)
		if !ok || err != nil || date.Format("2006-01-02") != text || result[text] {
			return nil, false
		}
		result[text] = true
	}
	return result, true
}
func validateIncomeRule(data map[string]any) bool {
	target, ok := data["target"].(string)
	from, dateOK := data["from"].(string)
	date, err := time.Parse("2006-01-02", from)
	if !ok || !dateOK || err != nil || date.Format("2006-01-02") != from || !incomePeriodStart(target, date) {
		return false
	}
	if _, ok := incomeInteger(data["amount"], 1, 9000000000000); !ok {
		return false
	}
	if _, ok := incomeInteger(data["deduction"], 0, 10000); !ok {
		return false
	}
	if _, ok := incomeInteger(data["offset"], 0, 12); !ok {
		return false
	}
	if _, ok := data["gross"].(bool); !ok {
		return false
	}
	if _, ok := data["confirmed"].(bool); !ok {
		return false
	}
	if data["rounding"] != "floor" && data["rounding"] != "nearest" && data["rounding"] != "ceil" {
		return false
	}
	if data["shift"] != "none" && data["shift"] != "previous" && data["shift"] != "next" {
		return false
	}
	payments, ok := data["payments"].(map[string]any)
	if !ok || len(payments) == 0 || len(payments) > 31 {
		return false
	}
	var shares int64
	for day, raw := range payments {
		var value int
		if _, err := fmt.Sscan(day, &value); err != nil || value < 1 || value > 31 || fmt.Sprint(value) != day {
			return false
		}
		share, ok := incomeInteger(raw, 1, 10000)
		if !ok {
			return false
		}
		shares += share
	}
	if shares != 10000 {
		return false
	}
	weekdays, ok := data["weekdays"].([]any)
	if !ok || len(weekdays) == 0 || len(weekdays) > 7 {
		return false
	}
	seen := map[int64]bool{}
	for _, raw := range weekdays {
		day, ok := incomeInteger(raw, 1, 7)
		if !ok || seen[day] {
			return false
		}
		seen[day] = true
	}
	holidays, ok := incomeDates(data["holidays"])
	if !ok {
		return false
	}
	workdays, ok := incomeDates(data["workdays"])
	if !ok {
		return false
	}
	for date := range holidays {
		if workdays[date] {
			return false
		}
	}
	effects, ok := data["effects"].(map[string]any)
	if !ok || len(effects) != 2 {
		return false
	}
	for _, kind := range []string{"vacation", "sick"} {
		effect, ok := effects[kind].(map[string]any)
		if !ok || len(effect) != 5 {
			return false
		}
		if effect["mode"] != "none" && effect["mode"] != "proportional" && effect["mode"] != "manual" {
			return false
		}
		if effect["basis"] != "gross" && effect["basis"] != "net" {
			return false
		}
		if effect["calendar"] != "calendar" && effect["calendar"] != "working" {
			return false
		}
		if _, ok := incomeInteger(effect["rate"], 0, 10000); !ok {
			return false
		}
		if _, ok := incomeInteger(effect["amount"], -9000000000000, 9000000000000); !ok {
			return false
		}
	}
	return true
}

func validateAbsenceBenefit(raw any, start, end string) bool {
	d, ok := raw.(map[string]any)
	if !ok || len(d) != 6 {
		return false
	}
	if _, ok := d["paid"].(bool); !ok {
		return false
	}
	if _, ok := d["confirmed"].(bool); !ok {
		return false
	}
	amount, aOK := incomeInteger(d["amount"], 0, 9000000000000)
	daily, dOK := incomeInteger(d["daily"], 0, 9000000000000)
	date, ok := d["date"].(string)
	parsed, err := time.Parse("2006-01-02", date)
	excluded, eOK := incomeDates(d["excluded"])
	first, _ := time.Parse("2006-01-02", start)
	last, _ := time.Parse("2006-01-02", end)
	days := int64(last.Sub(first).Hours()/24) + 1 - int64(len(excluded))
	if !aOK || !dOK || amount > 0 && daily > 0 || !ok || err != nil || parsed.Format("2006-01-02") != date || !eOK || days < 0 || last.Sub(first).Hours() > 730*24 || daily > 0 && days > 9000000000000/daily {
		return false
	}
	for day := range excluded {
		if day < start || day > end {
			return false
		}
	}
	return true
}
