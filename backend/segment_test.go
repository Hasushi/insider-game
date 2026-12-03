package main

import (
	"reflect"
	"testing"
)

func TestParseTimestamp(t *testing.T) {
	tests := []struct {
		in   string
		want int
		ok   bool
	}{
		{"00:00", 0, true},
		{"00:03", 3, true},
		{"1:05", 65, true},
		{"12:34", 754, true},
		{"75:00", 4500, true},
		{" 00:07 ", 7, true},
		{"1:02:03", 3723, true},
		{"0:00:59", 59, true},
		{"", 0, false},
		{"12", 0, false},
		{"aa:bb", 0, false},
		{"00:60", 0, false},
		{"1:60:00", 0, false},
		{"00:03.5", 0, false},
		{"-1:00", 0, false},
		{"00:-3", 0, false},
		{"1:2:3:4", 0, false},
		{":30", 0, false},
		{"00:", 0, false},
	}
	for _, tt := range tests {
		got, ok := parseTimestamp(tt.in)
		if got != tt.want || ok != tt.ok {
			t.Errorf("parseTimestamp(%q) = %d, %v; want %d, %v", tt.in, got, ok, tt.want, tt.ok)
		}
	}
}

func players(names ...string) []Player {
	ps := make([]Player, len(names))
	for i, n := range names {
		ps[i] = Player{Name: n, Master: i == 0}
	}
	return ps
}

func ptr(i int) *int { return &i }

func TestBuildSegments(t *testing.T) {
	ps := players("田中", "佐藤", "鈴木", "高橋")
	raw := []rawSegment{
		{"佐藤", "00:00", "それは食べ物ですか？"},
		{"田中", "00:03", "はい。"},
		{"不明", "00:05", "（聞き取れない発言）"},
		{"山田", "00:06", "名簿にない名前"},
		{"高橋", "01:10", "わかった、トマトですか？"},
	}
	want := []Segment{
		{ptr(1), 0, "それは食べ物ですか？"},
		{ptr(0), 3, "はい。"},
		{nil, 5, "（聞き取れない発言）"},
		{nil, 6, "名簿にない名前"},
		{ptr(3), 70, "わかった、トマトですか？"},
	}
	if got := buildSegments(ps, raw); !reflect.DeepEqual(got, want) {
		t.Errorf("got %+v, want %+v", got, want)
	}
}

func TestBuildSegmentsOffsetsNeverDecrease(t *testing.T) {
	ps := players("田中", "佐藤", "鈴木", "高橋")
	raw := []rawSegment{
		{"田中", "garbage", "先頭の壊れた時刻は 0"},
		{"田中", "00:10", "a"},
		{"田中", "00:04", "戻った時刻は直前の値"},
		{"田中", "nope", "壊れた時刻は直前の値"},
		{"田中", "00:12", "b"},
	}
	var got []int
	for _, s := range buildSegments(ps, raw) {
		got = append(got, s.OffsetSec)
	}
	if want := []int{0, 10, 10, 10, 12}; !reflect.DeepEqual(got, want) {
		t.Errorf("offsets = %v, want %v", got, want)
	}
}
