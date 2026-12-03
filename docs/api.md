# API 契約

アプリ（`app/`）とバックエンド（`backend/`）の間の契約。どちらかを変えるときは、先にこのファイルを変える。

## POST /v1/transcriptions

クイズ本編の録音を、点呼音声を手がかりに話者付きで文字起こしする。

### リクエスト

`multipart/form-data`。

| フィールド | 型 | 内容 |
| --- | --- | --- |
| `players` | テキスト（JSON） | プレイヤーの配列。順番が話者番号になる |
| `voice_0` から `voice_{n-1}` | ファイル | `players[i]` の点呼音声。AAC の m4a、モノラル、16kHz |
| `quiz` | ファイル | クイズ本編の録音。形式は点呼音声と同じ |

`players` の例:

```json
[
  {"name": "田中", "master": true},
  {"name": "佐藤", "master": false},
  {"name": "鈴木", "master": false},
  {"name": "高橋", "master": false}
]
```

制約:

- プレイヤーは 4 人から 10 人。`master: true` はちょうど 1 人
- `name` は前後の空白を除いて 1 文字以上 20 文字以下で、重複しない
- インサイダーが誰かは送らない。文字起こしに不要で、サーバーに渡す理由がない
- リクエスト全体は 32MB 以下

### レスポンス

`200 OK`、`application/json`。

```json
{
  "segments": [
    {"speaker": 1, "offsetSec": 0, "text": "それは食べ物ですか？"},
    {"speaker": 0, "offsetSec": 3, "text": "はい。"},
    {"speaker": null, "offsetSec": 5, "text": "（聞き取れない発言）"}
  ]
}
```

- `speaker` は `players` の添字。話者を判別できない発言は `null`
- `offsetSec` は本編録音の先頭からの経過秒数（整数）。発言順に並び、減らない
- ゲームマスターの「はい」「いいえ」のような短い返答も 1 発言として含む

### エラー

`{"error": "<日本語の説明>"}` を返す。

| ステータス | 場面 |
| --- | --- |
| `400` | リクエストが上の制約を満たさない |
| `413` | リクエストが 32MB を超える |
| `502` | Gemini の呼び出しに失敗した、または応答を解釈できなかった |

## GET /health

`200 OK` と本文 `ok` を返す。

`/healthz` にしないのは、Cloud Run が末尾が `z` のパスの一部を予約していて、`*.run.app` の `/healthz` はコンテナに届く前に 404 になるため。
