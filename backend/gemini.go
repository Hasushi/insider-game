package main

import (
	"context"
	"encoding/json"
	"fmt"
	"slices"

	"google.golang.org/genai"
)

// audioMIME is sent for every audio part, whatever content type the client uploaded.
const audioMIME = "audio/mp4"

const (
	introText       = "あなたはボードゲーム「インサイダーゲーム」の録音を文字起こしする書記です。まず各プレイヤーの点呼音声を渡します。声の特徴を覚えてください。"
	quizText        = "次がクイズ本編の録音です。"
	instructionText = "点呼音声を基準に、本編の各発言の話者を特定し、発言順に文字起こししてください。ゲームマスターの「はい」「いいえ」のような短い返答も省略しないでください。判別できない話者は「不明」としてください。timestamp は本編録音の先頭からの経過時間を MM:SS で書いてください。録音に実際に聞こえる発言だけを書き起こしてください。聞こえない発言を推測で補ったり作ったりしないでください。点呼音声の内容は本編の発言ではありません。本編に発言がまったくなければ segments は空の配列にしてください。"
)

type geminiTranscriber struct {
	client *genai.Client
	model  string
}

func (g *geminiTranscriber) Transcribe(ctx context.Context, req *TranscribeRequest) ([]Segment, error) {
	contents := []*genai.Content{genai.NewContentFromParts(buildParts(req), genai.RoleUser)}
	config := &genai.GenerateContentConfig{
		ResponseMIMEType: "application/json",
		ResponseSchema:   responseSchema(req.Players),
		Temperature:      genai.Ptr[float32](0),
	}
	resp, err := g.client.Models.GenerateContent(ctx, g.model, contents, config)
	if err != nil {
		return nil, fmt.Errorf("generate content: %w", err)
	}
	return parseModelOutput(req.Players, resp.Text())
}

// buildParts interleaves text and audio in one user turn:
// intro, each player's roll call, the quiz recording, then the instruction.
func buildParts(req *TranscribeRequest) []*genai.Part {
	parts := []*genai.Part{genai.NewPartFromText(introText)}
	for i, p := range req.Players {
		label := fmt.Sprintf("プレイヤー「%s」", p.Name)
		if p.Master {
			label += "（ゲームマスター）"
		}
		parts = append(parts,
			genai.NewPartFromText(label+"の点呼音声:"),
			genai.NewPartFromBytes(req.Voices[i], audioMIME))
	}
	return append(parts,
		genai.NewPartFromText(quizText),
		genai.NewPartFromBytes(req.Quiz, audioMIME),
		genai.NewPartFromText(instructionText))
}

// responseSchema constrains the model to {segments: [{speaker, timestamp, text}]}
// with speaker limited to the player names and "不明".
func responseSchema(players []Player) *genai.Schema {
	speakers := make([]string, 0, len(players)+1)
	for _, p := range players {
		speakers = append(speakers, p.Name)
	}
	if !slices.Contains(speakers, unknownSpeaker) {
		speakers = append(speakers, unknownSpeaker)
	}

	segment := &genai.Schema{
		Type: genai.TypeObject,
		Properties: map[string]*genai.Schema{
			"speaker":   {Type: genai.TypeString, Enum: speakers},
			"timestamp": {Type: genai.TypeString},
			"text":      {Type: genai.TypeString},
		},
		Required:         []string{"speaker", "timestamp", "text"},
		PropertyOrdering: []string{"speaker", "timestamp", "text"},
	}
	return &genai.Schema{
		Type: genai.TypeObject,
		Properties: map[string]*genai.Schema{
			"segments": {Type: genai.TypeArray, Items: segment},
		},
		Required: []string{"segments"},
	}
}

func parseModelOutput(players []Player, text string) ([]Segment, error) {
	var out struct {
		Segments []rawSegment `json:"segments"`
	}
	if err := json.Unmarshal([]byte(text), &out); err != nil {
		return nil, fmt.Errorf("parse model output: %w", err)
	}
	return buildSegments(players, out.Segments), nil
}
