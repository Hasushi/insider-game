package main

import (
	"encoding/json"
	"reflect"
	"strings"
	"testing"
)

func playersJSON(names ...string) string {
	ps := make([]Player, len(names))
	for i, n := range names {
		ps[i] = Player{Name: n, Master: i == 0}
	}
	b, _ := json.Marshal(ps)
	return string(b)
}

func TestParsePlayersValid(t *testing.T) {
	got, rerr := parsePlayers(`[{"name":" 田中 ","master":true},{"name":"佐藤"},{"name":"鈴木","master":false},{"name":"高橋","master":false}]`)
	if rerr != nil {
		t.Fatal(rerr)
	}
	want := []Player{{"田中", true}, {"佐藤", false}, {"鈴木", false}, {"高橋", false}}
	if !reflect.DeepEqual(got, want) {
		t.Errorf("got %+v, want %+v", got, want)
	}
}

func TestParsePlayersBoundaries(t *testing.T) {
	longName := func(i int) string { return strings.Repeat("あ", 19) + string(rune('A'+i)) }
	ten := make([]string, 10)
	for i := range ten {
		ten[i] = longName(i)
	}
	if _, rerr := parsePlayers(playersJSON(ten...)); rerr != nil {
		t.Errorf("10 players with 20-character names: %v", rerr)
	}
	if _, rerr := parsePlayers(playersJSON("田中", "佐藤", "鈴木", "高橋")); rerr != nil {
		t.Errorf("4 players: %v", rerr)
	}
}

func TestParsePlayersRejects(t *testing.T) {
	tests := []struct {
		name string
		raw  string
	}{
		{"not json", "田中,佐藤"},
		{"an object", `{"name":"田中"}`},
		{"null", "null"},
		{"three players", playersJSON("a", "b", "c")},
		{"eleven players", playersJSON("a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k")},
		{"duplicate names", playersJSON("田中", "佐藤", "鈴木", "佐藤")},
		{"duplicate after trim", playersJSON("田中", "佐藤", "鈴木", " 佐藤 ")},
		{"blank name", playersJSON("田中", "佐藤", "鈴木", "  ")},
		{"name over 20 characters", playersJSON("田中", "佐藤", "鈴木", strings.Repeat("あ", 21))},
		{"name is a number", `[{"name":1,"master":true},{"name":"b"},{"name":"c"},{"name":"d"}]`},
		{"two masters", `[{"name":"田中","master":true},{"name":"佐藤","master":true},{"name":"鈴木"},{"name":"高橋"}]`},
		{"no master", `[{"name":"田中"},{"name":"佐藤"},{"name":"鈴木"},{"name":"高橋"}]`},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if _, rerr := parsePlayers(tt.raw); rerr == nil || rerr.msg == "" {
				t.Errorf("parsePlayers(%s) should fail with a message", tt.raw)
			}
		})
	}
}
