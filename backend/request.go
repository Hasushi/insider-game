package main

import (
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"mime/multipart"
	"net/http"
	"strings"
	"unicode/utf8"
)

const (
	minPlayers      = 4
	maxPlayers      = 10
	maxNameRunes    = 20
	maxRequestBytes = 32 << 20
)

type Player struct {
	Name   string `json:"name"`
	Master bool   `json:"master"`
}

// TranscribeRequest is a request that already satisfies docs/api.md.
// Voices[i] is the roll-call sample of Players[i].
type TranscribeRequest struct {
	Players []Player
	Voices  [][]byte
	Quiz    []byte
}

// requestError carries the Japanese message shown to the client in msg.
// The cause, if any, is for logs only, so Error includes it and msg does not.
type requestError struct {
	msg string
	err error
}

func (e *requestError) Error() string {
	if e.err == nil {
		return e.msg
	}
	return e.msg + ": " + e.err.Error()
}
func (e *requestError) Unwrap() error { return e.err }

func badRequest(format string, args ...any) *requestError {
	return &requestError{msg: fmt.Sprintf(format, args...)}
}

func tooLarge(err error) bool {
	var mbe *http.MaxBytesError
	return errors.As(err, &mbe)
}

// parseRequest reads the multipart body of POST /v1/transcriptions.
// The caller wraps r.Body with http.MaxBytesReader.
func parseRequest(r *http.Request) (*TranscribeRequest, *requestError) {
	if err := r.ParseMultipartForm(maxRequestBytes); err != nil {
		return nil, &requestError{msg: "multipart/form-data として読み取れません", err: err}
	}
	form := r.MultipartForm

	raw := form.Value["players"]
	if len(raw) == 0 {
		return nil, badRequest("players フィールドがありません")
	}
	players, rerr := parsePlayers(raw[0])
	if rerr != nil {
		return nil, rerr
	}

	voices := make([][]byte, len(players))
	for i := range players {
		b, rerr := readFile(form, fmt.Sprintf("voice_%d", i))
		if rerr != nil {
			return nil, rerr
		}
		voices[i] = b
	}
	quiz, rerr := readFile(form, "quiz")
	if rerr != nil {
		return nil, rerr
	}
	return &TranscribeRequest{Players: players, Voices: voices, Quiz: quiz}, nil
}

// parsePlayers decodes the players field and returns players with trimmed names.
func parsePlayers(raw string) ([]Player, *requestError) {
	var players []Player
	if err := json.Unmarshal([]byte(raw), &players); err != nil {
		return nil, &requestError{msg: "players が JSON の配列として読み取れません", err: err}
	}
	if n := len(players); n < minPlayers || n > maxPlayers {
		return nil, badRequest("プレイヤーは %d 人から %d 人にしてください（%d 人）", minPlayers, maxPlayers, n)
	}

	seen := make(map[string]bool, len(players))
	masters := 0
	for i := range players {
		name := strings.TrimSpace(players[i].Name)
		if n := utf8.RuneCountInString(name); n < 1 || n > maxNameRunes {
			return nil, badRequest("players[%d] の name は前後の空白を除いて 1 文字以上 %d 文字以下にしてください", i, maxNameRunes)
		}
		if seen[name] {
			return nil, badRequest("name「%s」が重複しています", name)
		}
		seen[name] = true
		players[i].Name = name
		if players[i].Master {
			masters++
		}
	}
	if masters != 1 {
		return nil, badRequest("master: true はちょうど 1 人にしてください（%d 人）", masters)
	}
	return players, nil
}

func readFile(form *multipart.Form, field string) ([]byte, *requestError) {
	headers := form.File[field]
	if len(headers) == 0 {
		return nil, badRequest("%s ファイルがありません", field)
	}
	f, err := headers[0].Open()
	if err != nil {
		return nil, &requestError{msg: fmt.Sprintf("%s を読み取れません", field), err: err}
	}
	defer f.Close()
	b, err := io.ReadAll(f)
	if err != nil {
		return nil, &requestError{msg: fmt.Sprintf("%s を読み取れません", field), err: err}
	}
	if len(b) == 0 {
		return nil, badRequest("%s ファイルが空です", field)
	}
	return b, nil
}
