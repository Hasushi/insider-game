package main

import (
	"strconv"
	"strings"
)

const unknownSpeaker = "不明"

// Segment is one utterance in the response of POST /v1/transcriptions.
type Segment struct {
	Speaker   *int   `json:"speaker"`
	OffsetSec int    `json:"offsetSec"`
	Text      string `json:"text"`
}

// rawSegment is one utterance as the model reports it.
type rawSegment struct {
	Speaker   string `json:"speaker"`
	Timestamp string `json:"timestamp"`
	Text      string `json:"text"`
}

// parseTimestamp reads "MM:SS" or "H:MM:SS" into seconds.
func parseTimestamp(s string) (int, bool) {
	parts := strings.Split(strings.TrimSpace(s), ":")
	if len(parts) != 2 && len(parts) != 3 {
		return 0, false
	}
	total := 0
	for i, p := range parts {
		n, ok := parseDigits(p)
		if !ok || (i > 0 && n >= 60) {
			return 0, false
		}
		total = total*60 + n
	}
	return total, true
}

func parseDigits(s string) (int, bool) {
	if s == "" {
		return 0, false
	}
	for _, c := range s {
		if c < '0' || c > '9' {
			return 0, false
		}
	}
	n, err := strconv.Atoi(s)
	return n, err == nil
}

// buildSegments maps speaker names to player indexes and keeps offsets from decreasing.
// An unparseable or backwards timestamp takes the previous segment's offset.
func buildSegments(players []Player, raw []rawSegment) []Segment {
	index := make(map[string]int, len(players))
	for i, p := range players {
		index[p.Name] = i
	}

	segments := make([]Segment, 0, len(raw))
	prev := 0
	for _, r := range raw {
		var speaker *int
		if i, ok := index[strings.TrimSpace(r.Speaker)]; ok {
			speaker = &i
		}
		offset, ok := parseTimestamp(r.Timestamp)
		if !ok || offset < prev {
			offset = prev
		}
		prev = offset
		segments = append(segments, Segment{Speaker: speaker, OffsetSec: offset, Text: r.Text})
	}
	return segments
}
