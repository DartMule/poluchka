package main

import "time"

func validInterest(raw, kind any, id string, kinds map[string]string) bool {
	d, ok := raw.(map[string]any)
	if !ok || kind != "deposit" && kind != "savings" {
		return false
	}
	for k := range d {
		switch k {
		case "rate", "start", "end", "payout", "day", "target", "minimum", "topUp", "withdraw":
		default:
			return false
		}
	}
	if _, ok := incomeInteger(d["rate"], 1, 10000); !ok {
		return false
	}
	day, ok := incomeInteger(d["day"], 1, 31)
	if !ok {
		return false
	}
	for _, k := range []string{"minimum", "topUp", "withdraw"} {
		if _, ok := d[k].(bool); !ok {
			return false
		}
	}
	payout := d["payout"]
	if payout != "monthly" && payout != "daily" && payout != "maturity" {
		return false
	}
	if d["minimum"] == true && (kind != "savings" || payout != "monthly" || day != 31) {
		return false
	}
	if raw, exists := d["target"]; exists {
		target, ok := raw.(string)
		if !ok || target == id || kinds[target] != "account" {
			return false
		}
	}
	start, _ := d["start"].(string)
	a, err := time.Parse("2006-01-02", start)
	if err != nil || a.Year() < 1900 || a.Year() > 2200 {
		return false
	}
	if raw, exists := d["end"]; exists {
		end, _ := raw.(string)
		b, err := time.Parse("2006-01-02", end)
		return err == nil && b.After(a) && b.Year() <= 2200
	}
	return kind == "savings" && payout != "maturity"
}
