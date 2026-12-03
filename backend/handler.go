package main

import (
	"context"
	"encoding/json"
	"log/slog"
	"net/http"
	"time"
)

// geminiTimeout bounds one transcription. Cloud Run's request timeout is 600 s.
const geminiTimeout = 9 * time.Minute

// Transcriber turns a validated request into ordered segments.
type Transcriber interface {
	Transcribe(ctx context.Context, req *TranscribeRequest) ([]Segment, error)
}

type server struct {
	transcriber Transcriber
	model       string
	log         *slog.Logger
}

func newHandler(t Transcriber, model string, log *slog.Logger) http.Handler {
	s := &server{transcriber: t, model: model, log: log}
	mux := http.NewServeMux()
	mux.HandleFunc("POST /v1/transcriptions", s.transcribe)
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, _ *http.Request) {
		w.Write([]byte("ok"))
	})
	return mux
}

func (s *server) transcribe(w http.ResponseWriter, r *http.Request) {
	start := time.Now()
	attrs := []any{"model", s.model}
	status := http.StatusOK
	var cause error
	defer func() {
		attrs = append(attrs, "status", status, "latencyMs", time.Since(start).Milliseconds())
		switch {
		case status >= 500:
			s.log.Error("transcription failed", append(attrs, "error", cause.Error())...)
		case cause != nil:
			s.log.Warn("transcription rejected", append(attrs, "error", cause.Error())...)
		default:
			s.log.Info("transcription done", attrs...)
		}
	}()
	fail := func(code int, msg string, err error) {
		status, cause = code, err
		writeJSON(w, code, map[string]string{"error": msg})
	}

	r.Body = http.MaxBytesReader(w, r.Body, maxRequestBytes)
	req, rerr := parseRequest(r)
	if rerr != nil {
		if tooLarge(rerr) {
			fail(http.StatusRequestEntityTooLarge, "リクエストが 32MB を超えています", rerr)
			return
		}
		fail(http.StatusBadRequest, rerr.msg, rerr)
		return
	}
	voiceBytes := make([]int, len(req.Voices))
	for i, v := range req.Voices {
		voiceBytes[i] = len(v)
	}
	attrs = append(attrs, "players", len(req.Players), "voiceBytes", voiceBytes, "quizBytes", len(req.Quiz))

	ctx, cancel := context.WithTimeout(r.Context(), geminiTimeout)
	defer cancel()
	segments, err := s.transcriber.Transcribe(ctx, req)
	if err != nil {
		fail(http.StatusBadGateway, "文字起こしに失敗しました。時間をおいてもう一度お試しください", err)
		return
	}
	if segments == nil {
		segments = []Segment{}
	}
	attrs = append(attrs, "segments", len(segments))
	writeJSON(w, http.StatusOK, map[string]any{"segments": segments})
}

func writeJSON(w http.ResponseWriter, status int, body any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	json.NewEncoder(w).Encode(body)
}
