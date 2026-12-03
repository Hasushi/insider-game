package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"reflect"
	"strings"
	"testing"
)

type fakeTranscriber struct {
	segments []Segment
	err      error
	got      *TranscribeRequest
}

func (f *fakeTranscriber) Transcribe(_ context.Context, req *TranscribeRequest) ([]Segment, error) {
	f.got = req
	return f.segments, f.err
}

const validPlayers = `[{"name":"田中","master":true},{"name":"佐藤","master":false},{"name":"鈴木","master":false},{"name":"高橋","master":false}]`

type form struct {
	players string
	files   map[string][]byte
}

func validForm() form {
	return form{
		players: validPlayers,
		files: map[string][]byte{
			"voice_0": []byte("v0"), "voice_1": []byte("v1"), "voice_2": []byte("v2"), "voice_3": []byte("v3"),
			"quiz": []byte("quiz"),
		},
	}
}

func (f form) request(t *testing.T) *http.Request {
	t.Helper()
	var body bytes.Buffer
	mw := multipart.NewWriter(&body)
	if f.players != "" {
		if err := mw.WriteField("players", f.players); err != nil {
			t.Fatal(err)
		}
	}
	for name, data := range f.files {
		w, err := mw.CreateFormFile(name, name+".m4a")
		if err != nil {
			t.Fatal(err)
		}
		w.Write(data)
	}
	mw.Close()
	req := httptest.NewRequest(http.MethodPost, "/v1/transcriptions", &body)
	req.Header.Set("Content-Type", mw.FormDataContentType())
	return req
}

func serve(t *testing.T, tr Transcriber, req *http.Request) *httptest.ResponseRecorder {
	t.Helper()
	rec := httptest.NewRecorder()
	newHandler(tr, "test-model", slog.New(slog.NewJSONHandler(io.Discard, nil))).ServeHTTP(rec, req)
	return rec
}

func errorBody(t *testing.T, rec *httptest.ResponseRecorder) string {
	t.Helper()
	var body struct {
		Error string `json:"error"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &body); err != nil || body.Error == "" {
		t.Fatalf("body is not {\"error\": \"...\"}: %q (%v)", rec.Body.String(), err)
	}
	return body.Error
}

func TestTranscribeSuccess(t *testing.T) {
	fake := &fakeTranscriber{segments: []Segment{
		{Speaker: ptr(1), OffsetSec: 0, Text: "それは食べ物ですか？"},
		{Speaker: ptr(0), OffsetSec: 3, Text: "はい。"},
		{Speaker: nil, OffsetSec: 5, Text: "（聞き取れない発言）"},
	}}
	rec := serve(t, fake, validForm().request(t))

	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d, body %s", rec.Code, rec.Body)
	}
	if ct := rec.Header().Get("Content-Type"); ct != "application/json" {
		t.Errorf("Content-Type = %q", ct)
	}
	want := `{"segments":[{"speaker":1,"offsetSec":0,"text":"それは食べ物ですか？"},{"speaker":0,"offsetSec":3,"text":"はい。"},{"speaker":null,"offsetSec":5,"text":"（聞き取れない発言）"}]}`
	if got := strings.TrimSpace(rec.Body.String()); got != want {
		t.Errorf("body = %s\nwant   %s", got, want)
	}

	if fake.got == nil {
		t.Fatal("transcriber was not called")
	}
	wantPlayers := []Player{{"田中", true}, {"佐藤", false}, {"鈴木", false}, {"高橋", false}}
	if !reflect.DeepEqual(fake.got.Players, wantPlayers) {
		t.Errorf("players = %+v", fake.got.Players)
	}
	wantVoices := [][]byte{[]byte("v0"), []byte("v1"), []byte("v2"), []byte("v3")}
	if !reflect.DeepEqual(fake.got.Voices, wantVoices) {
		t.Errorf("voices = %q, want %q", fake.got.Voices, wantVoices)
	}
	if string(fake.got.Quiz) != "quiz" {
		t.Errorf("quiz = %q", fake.got.Quiz)
	}
}

func TestTranscribeEmptySegmentsIsEmptyArray(t *testing.T) {
	rec := serve(t, &fakeTranscriber{}, validForm().request(t))
	if rec.Code != http.StatusOK || strings.TrimSpace(rec.Body.String()) != `{"segments":[]}` {
		t.Errorf("status %d, body %s", rec.Code, rec.Body)
	}
}

func TestTranscribeTrimsPlayerNames(t *testing.T) {
	f := validForm()
	f.players = `[{"name":"  田中 ","master":true},{"name":"佐藤","master":false},{"name":"鈴木","master":false},{"name":"高橋","master":false}]`
	fake := &fakeTranscriber{}
	if rec := serve(t, fake, f.request(t)); rec.Code != http.StatusOK {
		t.Fatalf("status = %d, body %s", rec.Code, rec.Body)
	}
	if got := fake.got.Players[0].Name; got != "田中" {
		t.Errorf("name = %q, want trimmed", got)
	}
}

func TestTranscribeBadRequests(t *testing.T) {
	without := func(field string) form {
		f := validForm()
		delete(f.files, field)
		return f
	}
	with := func(mutate func(*form)) form {
		f := validForm()
		mutate(&f)
		return f
	}

	tests := []struct {
		name string
		form form
	}{
		{"missing quiz", without("quiz")},
		{"missing voice", without("voice_2")},
		{"empty quiz", with(func(f *form) { f.files["quiz"] = nil })},
		{"empty voice", with(func(f *form) { f.files["voice_1"] = nil })},
		{"missing players", with(func(f *form) { f.players = "" })},
		{"duplicate names", with(func(f *form) { f.players = playersJSON("田中", "佐藤", "鈴木", "佐藤") })},
		{"two masters", with(func(f *form) {
			f.players = `[{"name":"田中","master":true},{"name":"佐藤","master":true},{"name":"鈴木","master":false},{"name":"高橋","master":false}]`
		})},
		{"voice file missing for a fifth player", with(func(f *form) { f.players = playersJSON("田中", "佐藤", "鈴木", "高橋", "山田") })},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			fake := &fakeTranscriber{}
			rec := serve(t, fake, tt.form.request(t))
			if rec.Code != http.StatusBadRequest {
				t.Fatalf("status = %d, want 400 (body %s)", rec.Code, rec.Body)
			}
			errorBody(t, rec)
			if fake.got != nil {
				t.Error("transcriber must not be called for an invalid request")
			}
		})
	}
}

func TestTranscribeNotMultipart(t *testing.T) {
	req := httptest.NewRequest(http.MethodPost, "/v1/transcriptions", strings.NewReader("{}"))
	req.Header.Set("Content-Type", "application/json")
	rec := serve(t, &fakeTranscriber{}, req)
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("status = %d", rec.Code)
	}
	errorBody(t, rec)
}

func TestTranscribeTooLarge(t *testing.T) {
	f := validForm()
	f.files["quiz"] = make([]byte, maxRequestBytes+1)
	fake := &fakeTranscriber{}
	rec := serve(t, fake, f.request(t))
	if rec.Code != http.StatusRequestEntityTooLarge {
		t.Fatalf("status = %d, want 413", rec.Code)
	}
	errorBody(t, rec)
	if fake.got != nil {
		t.Error("transcriber must not be called")
	}
}

func TestTranscribeGeminiFailure(t *testing.T) {
	rec := serve(t, &fakeTranscriber{err: errors.New("vertex: 503")}, validForm().request(t))
	if rec.Code != http.StatusBadGateway {
		t.Fatalf("status = %d, want 502", rec.Code)
	}
	if msg := errorBody(t, rec); strings.Contains(msg, "vertex") {
		t.Errorf("internal cause leaked to the client: %q", msg)
	}
}

func TestTranscribeLogsNoTranscriptText(t *testing.T) {
	var logs bytes.Buffer
	fake := &fakeTranscriber{segments: []Segment{{Speaker: ptr(0), OffsetSec: 1, Text: "秘密の答えはトマト"}}}
	rec := httptest.NewRecorder()
	newHandler(fake, "test-model", slog.New(slog.NewJSONHandler(&logs, nil))).ServeHTTP(rec, validForm().request(t))

	line := logs.String()
	if strings.Contains(line, "トマト") {
		t.Errorf("transcript text was logged: %s", line)
	}
	var entry map[string]any
	if err := json.Unmarshal([]byte(line), &entry); err != nil {
		t.Fatalf("log line is not JSON: %q", line)
	}
	if entry["players"] != float64(4) || entry["segments"] != float64(1) || entry["model"] != "test-model" || entry["quizBytes"] != float64(4) {
		t.Errorf("log line misses expected fields: %s", line)
	}
}

func TestHealthz(t *testing.T) {
	rec := serve(t, &fakeTranscriber{}, httptest.NewRequest(http.MethodGet, "/healthz", nil))
	if rec.Code != http.StatusOK || rec.Body.String() != "ok" {
		t.Errorf("status %d, body %q", rec.Code, rec.Body)
	}
}

func TestMethodNotAllowed(t *testing.T) {
	rec := serve(t, &fakeTranscriber{}, httptest.NewRequest(http.MethodGet, "/v1/transcriptions", nil))
	if rec.Code != http.StatusMethodNotAllowed {
		t.Errorf("status = %d, want 405", rec.Code)
	}
}
