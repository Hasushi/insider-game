package main

import (
	"bytes"
	"reflect"
	"testing"
)

func fixtureRequest() *TranscribeRequest {
	return &TranscribeRequest{
		Players: []Player{{"田中", true}, {"佐藤", false}, {"鈴木", false}, {"高橋", false}},
		Voices:  [][]byte{[]byte("v0"), []byte("v1"), []byte("v2"), []byte("v3")},
		Quiz:    []byte("quiz"),
	}
}

func TestBuildParts(t *testing.T) {
	req := fixtureRequest()
	parts := buildParts(req)

	if want := 1 + 2*len(req.Players) + 3; len(parts) != want {
		t.Fatalf("got %d parts, want %d", len(parts), want)
	}
	if parts[0].Text != introText {
		t.Errorf("parts[0] = %q, want the intro", parts[0].Text)
	}
	wantLabels := []string{
		"プレイヤー「田中」（ゲームマスター）の点呼音声:",
		"プレイヤー「佐藤」の点呼音声:",
		"プレイヤー「鈴木」の点呼音声:",
		"プレイヤー「高橋」の点呼音声:",
	}
	for i := range req.Players {
		label, audio := parts[1+2*i], parts[2+2*i]
		if label.Text != wantLabels[i] {
			t.Errorf("label %d = %q, want %q", i, label.Text, wantLabels[i])
		}
		if audio.InlineData == nil || !bytes.Equal(audio.InlineData.Data, req.Voices[i]) {
			t.Errorf("part after label %d is not voice %d", i, i)
		}
	}
	n := len(parts)
	if parts[n-3].Text != quizText {
		t.Errorf("quiz label = %q", parts[n-3].Text)
	}
	if parts[n-2].InlineData == nil || !bytes.Equal(parts[n-2].InlineData.Data, req.Quiz) {
		t.Error("quiz audio is missing before the instruction")
	}
	if parts[n-1].Text != instructionText {
		t.Errorf("last part = %q, want the instruction", parts[n-1].Text)
	}
	for i, p := range parts {
		if p.InlineData != nil && p.InlineData.MIMEType != "audio/mp4" {
			t.Errorf("parts[%d] mime = %q, want audio/mp4", i, p.InlineData.MIMEType)
		}
	}
}

func TestResponseSchemaSpeakerEnum(t *testing.T) {
	speaker := func(ps []Player) []string {
		s := responseSchema(ps)
		return s.Properties["segments"].Items.Properties["speaker"].Enum
	}
	if got, want := speaker(fixtureRequest().Players), []string{"田中", "佐藤", "鈴木", "高橋", "不明"}; !reflect.DeepEqual(got, want) {
		t.Errorf("enum = %v, want %v", got, want)
	}
	named := []Player{{"不明", true}, {"b", false}, {"c", false}, {"d", false}}
	if got, want := speaker(named), []string{"不明", "b", "c", "d"}; !reflect.DeepEqual(got, want) {
		t.Errorf("enum with a player named 不明 = %v, want no duplicate %v", got, want)
	}
}

func TestParseModelOutput(t *testing.T) {
	ps := fixtureRequest().Players
	got, err := parseModelOutput(ps, `{"segments":[{"speaker":"佐藤","timestamp":"00:01","text":"こんにちは"},{"speaker":"不明","timestamp":"00:02","text":"…"}]}`)
	if err != nil {
		t.Fatal(err)
	}
	want := []Segment{{ptr(1), 1, "こんにちは"}, {nil, 2, "…"}}
	if !reflect.DeepEqual(got, want) {
		t.Errorf("got %+v, want %+v", got, want)
	}

	if got, err := parseModelOutput(ps, `{"segments":[]}`); err != nil || len(got) != 0 {
		t.Errorf("empty segments: got %v, %v", got, err)
	}
	for _, bad := range []string{"", "not json", `{"segments":[{"speaker":`} {
		if _, err := parseModelOutput(ps, bad); err == nil {
			t.Errorf("parseModelOutput(%q) should fail", bad)
		}
	}
}
