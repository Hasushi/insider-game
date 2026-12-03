# backend

インサイダーゲームの文字起こし API。クイズ本編の録音を、各プレイヤーの点呼音声を手がかりに、Vertex AI の Gemini で話者付きの文字起こしにする。
リクエストとレスポンスの形は [`docs/api.md`](../docs/api.md) が正で、このサービスはそれをそのまま実装している。

- `POST /v1/transcriptions`: 点呼音声と本編録音を受け取り、`{segments: [{speaker, offsetSec, text}]}` を返す
- `GET /health`: `ok` を返す

音声はすべて `audio/mp4` として Gemini にインラインで渡す。保存はしない。ログには人数、音声のバイト数、モデル、所要時間、発言数だけを残し、文字起こしの本文は残さない。

## 環境変数

| 変数 | 既定値 | 内容 |
| --- | --- | --- |
| `PORT` | `8080` | 待ち受けるポート |
| `GOOGLE_CLOUD_PROJECT` | なし（必須） | Vertex AI を呼ぶ GCP プロジェクト |
| `GOOGLE_CLOUD_LOCATION` | `global` | 現行の Gemini は `global` でだけ動く |
| `GEMINI_MODEL` | `gemini-4-neon` | 使うモデル |

認証は Application Default Credentials を使う。Cloud Run ではサービスアカウントが、手元では `gcloud auth application-default login` で作った認証情報が使われる。

## タイムアウト

Gemini の呼び出しは 9 分で打ち切る。サーバーの書き込みタイムアウトはそれより長い 11 分にしてある。Cloud Run のリクエストタイムアウトは 600 秒に設定すること。
音声は 32MB まですべてメモリ上で扱い、上限いっぱいだと数倍のメモリを使う。Cloud Run のメモリは余裕を持たせる。

## 手元で動かす

```sh
cd backend
GOOGLE_CLOUD_PROJECT=<project-id> go run .
```

## テスト

```sh
go vet ./...
go test ./...
```

Gemini を呼ばないテストだけで、ネットワークは使わない。

## スモークテスト

起動中のサーバー（手元でも Cloud Run でもよい）に、合成した 4 人分の音声を送って結果を確かめる。

```sh
scripts/smoke.sh http://localhost:8080
```

macOS の `say` と `ffmpeg` で音声を作り、次の 2 件を `/v1/transcriptions` に POST して発言を表示する。

- `speakers`: 4 人のクイズ。期待する 12 発言の話者のうち、順序どおりに一致したものが 10 以上なら成功
- `silence`: 点呼音声は同じで、本編を 20 秒の無音にしたもの。発言が 0 件なら成功。無音から発言を作り出していないかを見る

どちらかでステータスが 200 でないか、条件を満たさなければ、両方を試したあとに終了コード 1 で終わる。
認証が必要なサービスには、`ID_TOKEN` に ID トークンを入れると `Authorization: Bearer` で送る。

## コンテナ

```sh
docker build -t insider-game-backend .
```

`golang:1.26` で静的な linux/amd64 のバイナリを作り、`distroless/static-debian12:nonroot` に載せる。`$PORT` で待ち受ける。
