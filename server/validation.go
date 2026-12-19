package main

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"time"
)

func validateEvent(e Event, kinds map[string]string, entities map[string]Event) error {
	if (e.Entity == "settings") != (e.Kind == "settings") {
		return errors.New("reserved settings ID")
	}
	for prefix, kind := range map[string]string{"plan:": "plan", "review:": "review", "paid:": "operation", "payment:": "payment", "rule:": "incomeRule", "earned:": "expected", "absencepay:": "expected", "eventlink:": "eventLink"} {
		if strings.HasPrefix(e.Entity, prefix) && e.Kind != kind {
			return errors.New("reserved entity ID")
		}
	}

	var data map[string]any
	decoder := json.NewDecoder(bytes.NewReader(e.Data))
	decoder.UseNumber()
	if err := decoder.Decode(&data); err != nil || data == nil {
		return errors.New("event data must be an object")
	}
	allowed := map[string]string{"account": "name opening cash savingType interest", "operation": "type account amount date category note to payment expected goal released allocations cancelled", "plan": "month total limits", "payment": "name amount date monthly yearly template key goal", "goal": "name target deadline", "contribution": "goal amount date", "expected": "amount date closed", "freshness": "date signature", "review": "week completed", "settings": "animations evening weekly payments hour minute bufferTarget bufferGoal"}
	allowed["eventLink"] = "event record label"
	allowed["incomeSource"] = "name start end"
	allowed["incomeRule"] = "source target from amount gross deduction offset rounding shift confirmed payments weekdays holidays workdays effects enabled bonusBasis bonusRate factor proration fraction prorateEmployment employmentCalendar"
	allowed["incomeAbsence"] = "source type start end cancelled benefit"
	allowed["expected"] += " confirmed suppressed manual source target period day rule ruleVersion calculation absence part"
	for key := range data {
		if !strings.Contains(" "+allowed[e.Kind]+" ", " "+key+" ") {
			return errors.New("unknown event field")
		}
	}

	text := func(key string, required bool) bool {
		v, ok := data[key].(string)
		limit := 4000
		if e.Kind == "expected" && key == "calculation" {
			limit = 32000
		}
		return ok && len(v) <= limit && (!required || strings.TrimSpace(v) != "")
	}
	amount := func(key string, positive bool) bool {
		n, ok := data[key].(json.Number)
		if !ok {
			return false
		}
		v, err := n.Int64()
		return err == nil && v >= -9000000000000 && v <= 9000000000000 && (!positive || v > 0)
	}
	nonnegative := func(key string) bool {
		if !amount(key, false) {
			return false
		}
		v, _ := data[key].(json.Number).Int64()
		return v >= 0
	}
	date := func(key string) bool {
		v, ok := data[key].(string)
		if !ok {
			return false
		}
		parsed, err := time.Parse("2006-01-02", v)
		return err == nil && parsed.Format("2006-01-02") == v
	}
	reference := func(key, kind string) bool { id, ok := data[key].(string); return ok && kinds[id] == kind }
	optionalBool := func(key string) bool {
		v, ok := data[key]
		if !ok {
			return true
		}
		_, ok = v.(bool)
		return ok
	}
	valid := false
	switch e.Kind {
	case "account":
		valid = text("name", true) && amount("opening", false) && optionalBool("cash")
		if saving, ok := data["savingType"]; ok {
			valid = valid && data["cash"] != true && (saving == "savings" || saving == "deposit")
		}
		if raw, ok := data["interest"]; ok {
			valid = valid && validInterest(raw, data["savingType"], e.Entity, kinds)
		}
	case "operation":
		kind, _ := data["type"].(string)
		valid = reference("account", "account") && date("date") && amount("amount", kind != "adjustment") && text("category", false) && text("note", false) && optionalBool("cancelled")
		switch kind {
		case "expense":
			valid = valid && text("category", true)
		case "income", "adjustment":
		case "refund", "reimbursement":
			allocations, ok := data["allocations"].(map[string]any)
			valid = valid && ok && len(allocations) > 0 && (kind != "refund" || len(allocations) == 1)
			if valid {
				total, _ := data["amount"].(json.Number).Int64()
				var sum int64
				for id, raw := range allocations {
					n, ok := raw.(json.Number)
					if !ok {
						return errors.New("invalid reimbursement allocation")
					}
					v, err := n.Int64()
					var source struct {
						Type string `json:"type"`
					}
					if err != nil || v <= 0 || v > total || kinds[id] != "operation" || id == e.Entity ||
						json.Unmarshal(entities[id].Data, &source) != nil || source.Type != "expense" {
						return errors.New("invalid source expense")
					}
					sum += v
					if sum > total {
						return errors.New("allocations exceed receipt")
					}
				}
				valid = sum == total
			}
		case "transfer":
			valid = valid && reference("to", "account") && data["to"] != data["account"]
		default:
			valid = false
		}
		if _, ok := data["to"]; ok && kind != "transfer" {
			valid = false
		}
		if _, ok := data["payment"]; ok {
			valid = valid && kind == "expense" && text("payment", true)
		}
		if _, ok := data["expected"]; ok {
			valid = valid && (kind == "income" || kind == "refund" || kind == "reimbursement") && reference("expected", "expected")
		}
		if _, ok := data["allocations"]; ok && kind != "refund" && kind != "reimbursement" {
			valid = false
		}
		_, hasGoal := data["goal"]
		_, hasReleased := data["released"]
		if hasGoal || hasReleased {
			used, ok := data["released"].(map[string]any)
			valid = valid && kind == "expense" && text("payment", true) && reference("goal", "goal") && ok
			if valid {
				paid, _ := data["amount"].(json.Number).Int64()
				var sum int64
				for id, raw := range used {
					n, ok := raw.(json.Number)
					if !ok {
						return errors.New("invalid released reserve")
					}
					v, err := n.Int64()
					if err != nil || v <= 0 || v > paid || kinds[id] != "contribution" {
						return errors.New("invalid released contribution")
					}
					sum += v
					if sum > paid {
						return errors.New("released reserve exceeds payment")
					}
				}
			}
		}
	case "plan":
		month, ok := data["month"].(string)
		parsed, err := time.Parse("2006-01", month)
		valid = ok && err == nil && parsed.Format("2006-01") == month && e.Entity == "plan:"+month && nonnegative("total")
		limits, ok := data["limits"].(map[string]any)
		valid = valid && ok
		var sum int64
		for category, value := range limits {
			n, ok := value.(json.Number)
			if !ok {
				return errors.New("invalid limit")
			}
			v, err := n.Int64()
			if err != nil || v < 0 || v > 9000000000000 || strings.TrimSpace(category) == "" || len(category) > 4000 {
				return errors.New("invalid limit")
			}
			sum += v
			if sum > 9000000000000 {
				return errors.New("limits exceed budget")
			}
		}
		if valid {
			total, _ := data["total"].(json.Number).Int64()
			valid = sum <= total
		}
	case "payment":
		valid = text("name", true) && amount("amount", true) && date("date") && optionalBool("monthly") && optionalBool("yearly") && !(data["monthly"] == true && data["yearly"] == true)
		if data["goal"] != nil {
			valid = valid && reference("goal", "goal")
		}
		if _, ok := data["template"]; ok {
			valid = valid && reference("template", "payment") && text("key", true)
		}
	case "goal":
		valid = text("name", true) && amount("target", true)
		if _, ok := data["deadline"]; ok {
			valid = valid && date("deadline")
		}
	case "contribution":
		valid = reference("goal", "goal") && amount("amount", true) && date("date")
	case "expected":
		valid = amount("amount", data["suppressed"] != true) && nonnegative("amount") && date("date") && optionalBool("closed") && optionalBool("confirmed") && optionalBool("manual") && optionalBool("suppressed")
		_, generated := data["source"]
		if generated {
			if _, ok := data["absence"]; ok {
				valid = false
			}
			if _, ok := data["part"]; ok {
				valid = false
			}
			valid = valid && reference("source", "incomeSource") && reference("rule", "incomeRule") && text("ruleVersion", true) && text("calculation", true)
			period, ok := data["period"].(string)
			start, err := time.Parse("2006-01", period)
			target, _ := data["target"].(string)
			day, dayOK := incomeInteger(data["day"], 1, 31)
			valid = valid && ok && err == nil && start.Format("2006-01") == period && incomePeriodStart(target, start) && dayOK &&
				e.Entity == "earned:"+data["source"].(string)+":"+target+":"+period+":"+fmt.Sprint(day)
			if valid {
				var rule struct {
					Source string `json:"source"`
					Target string `json:"target"`
				}
				valid = json.Unmarshal(entities[data["rule"].(string)].Data, &rule) == nil && rule.Source == data["source"] && rule.Target == target
			}
		} else if _, linked := data["absence"]; linked {
			part, partOK := incomeInteger(data["part"], 0, 30)
			valid = valid && reference("absence", "incomeAbsence") && partOK && text("calculation", true) && e.Entity == "absencepay:"+fmt.Sprint(data["absence"])+":"+fmt.Sprint(part)
			for _, key := range []string{"target", "period", "day", "rule", "ruleVersion"} {
				if _, ok := data[key]; ok {
					valid = false
				}
			}
		} else {
			valid = valid && !strings.HasPrefix(e.Entity, "absencepay:") && !strings.HasPrefix(e.Entity, "earned:")
			for _, key := range []string{"target", "period", "day", "rule", "ruleVersion", "calculation", "manual", "suppressed", "part"} {
				if _, ok := data[key]; ok {
					valid = false
				}
			}
		}
	case "eventLink":
		record, ok := data["record"].(string)
		valid = ok && reference("event", "incomeAbsence") && text("label", false) && e.Entity == "eventlink:"+record
		if valid {
			var linked map[string]any
			valid = json.Unmarshal(entities[record].Data, &linked) == nil
			switch kinds[record] {
			case "operation":
				// Тип операции может измениться после привязки; связь хранит её идентичность.
			case "payment":
				valid = valid && linked["monthly"] != true && linked["yearly"] != true && linked["template"] == nil
			case "expected":
				valid = valid && linked["source"] == nil && linked["absence"] == nil
			default:
				valid = false
			}
		}
	case "incomeSource":
		valid = text("name", true)
		if _, ok := data["start"]; ok {
			valid = valid && date("start")
		}
		if _, ok := data["end"]; ok {
			valid = valid && date("end")
		}
		if valid && data["start"] != nil && data["end"] != nil {
			valid = data["start"].(string) <= data["end"].(string)
		}
	case "incomeRule":
		valid = reference("source", "incomeSource") && validateIncomeRule(data) &&
			e.Entity == "rule:"+data["source"].(string)+":"+data["target"].(string)+":"+data["from"].(string)
	case "incomeAbsence":
		valid = reference("source", "incomeSource") && (data["type"] == "vacation" || data["type"] == "sick" || data["type"] == "unpaid") && date("start") && date("end") && optionalBool("cancelled")
		if valid {
			valid = data["start"].(string) <= data["end"].(string)
			if benefit, exists := data["benefit"]; exists {
				valid = valid && validateAbsenceBenefit(benefit, data["start"].(string), data["end"].(string))
				if valid && data["type"] == "unpaid" {
					valid = benefit.(map[string]any)["paid"] == false
				}
			}
		}
	case "freshness":
		_, signatureOK := data["signature"].(string)
		valid = date("date") && signatureOK
	case "review":
		valid = date("week") && date("completed")
	case "settings":
		valid = true
		if _, ok := data["bufferTarget"]; ok {
			valid = valid && nonnegative("bufferTarget")
		}
		if data["bufferGoal"] != nil {
			valid = valid && reference("bufferGoal", "goal")
		}
		for _, key := range []string{"animations", "evening", "weekly", "payments"} {
			valid = valid && optionalBool(key)
		}
		for key, upper := range map[string]int64{"hour": 23, "minute": 59} {
			if value, ok := data[key]; ok {
				n, ok := value.(json.Number)
				if !ok {
					return errors.New("invalid notification time")
				}
				v, err := n.Int64()
				valid = valid && err == nil && v >= 0 && v <= upper
			}
		}
	}
	if !valid {
		return errors.New("invalid " + e.Kind + " data")
	}
	return nil
}
