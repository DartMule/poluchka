package main

import (
	"encoding/json"
	"testing"
)

func TestBufferSettingsSchema(t *testing.T) {
	event := func(id, entity, kind, data string) Event {
		return Event{ID: id, Entity: entity, Kind: kind, Parents: []string{}, Data: json.RawMessage(data)}
	}
	base, err := mergeEvents(nil, []Event{
		event("goal1", "goal", "goal", `{"name":"Подушка","target":30000}`),
		event("settings1", "settings", "settings", `{"bufferTarget":30000,"bufferGoal":"goal"}`),
	})
	if err != nil {
		t.Fatal(err)
	}
	for _, data := range []string{
		`{"bufferTarget":-1}`, `{"bufferTarget":1.5}`, `{"bufferTarget":9000000000001}`,
		`{"bufferTarget":100,"bufferGoal":"missing"}`, `{"bufferTarget":"100"}`,
	} {
		bad := event("bad", "settings", "settings", data)
		bad.Parents = []string{"settings1"}
		if _, err := mergeEvents(base, []Event{bad}); err == nil {
			t.Fatal("invalid buffer accepted", data)
		}
	}
	off := event("settings2", "settings", "settings", `{"bufferTarget":0,"bufferGoal":null}`)
	off.Parents = []string{"settings1"}
	if _, err := mergeEvents(base, []Event{off}); err != nil {
		t.Fatal(err)
	}
}
