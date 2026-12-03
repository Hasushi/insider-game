# infra

バックエンド（`backend/`）を GCP の `hasu-play-ground`（プロジェクト番号 951161180207）に載せる Terraform。
リージョンは `asia-northeast1`。

## 作るもの

| 種類 | 名前 | 役割 |
| --- | --- | --- |
| API | run、artifactregistry、cloudbuild、aiplatform、iam | `disable_on_destroy = false`。destroy しても無効にしない |
| Artifact Registry | `insider-game`（Docker） | バックエンドのイメージ置き場 |
| GCS バケット | `hasu-play-ground-build-source` | ビルドのソースとログ。3 日で消える |
| サービスアカウント | `insider-backend` | Cloud Run の実行用。`roles/aiplatform.user` だけを持つ |
| サービスアカウント | `insider-builder` | Cloud Build 用（下の表） |
| Cloud Run | `insider-backend` | 1 vCPU、512Mi、タイムアウト 600 秒、インスタンス 0 から 3、未認証で呼べる |

Cloud Run には `GOOGLE_CLOUD_PROJECT`、`GOOGLE_CLOUD_LOCATION`（`global`）、`GEMINI_MODEL`（`gemini-4-neon`）を渡す。

`insider-builder` の権限は `gcloud builds submit` を実際に走らせて削った最小の組み合わせ。

| 対象 | ロール | 理由 |
| --- | --- | --- |
| Artifact Registry `insider-game` | `artifactregistry.writer` | イメージの push |
| ビルド用バケット | `storage.objectViewer` | アップロードされたソースの読み取り |
| ビルド用バケット | `storage.legacyBucketWriter` | ログの書き込み。`objectCreator` だけだと `does not have access to the bucket` で失敗する |

プロジェクト全体への権限は持たない。ログは Cloud Logging ではなく `gs://hasu-play-ground-build-source/logs/` に出る（`cloudbuild.yaml` で `logging: GCS_ONLY` にしている）。

## 初回の準備

state を置くバケットだけは Terraform の外で、一度だけ作る。

```sh
export CLOUDSDK_CORE_ACCOUNT=hasuprog1225@gmail.com CLOUDSDK_CORE_PROJECT=hasu-play-ground
gcloud storage buckets create gs://hasu-play-ground-tfstate \
  --location=asia-northeast1 --uniform-bucket-level-access
gcloud storage buckets update gs://hasu-play-ground-tfstate --versioning
```

Terraform は Application Default Credentials（`gcloud auth application-default login`）で動く。

## デプロイ

```sh
CLOUDSDK_CORE_ACCOUNT=hasuprog1225@gmail.com scripts/deploy.sh
```

`CLOUDSDK_CORE_PROJECT` を省くと `hasu-play-ground` を使う。何度実行しても同じ状態に収束する。

1. `terraform init` と、API、Artifact Registry、ビルド用の SA とバケットだけの `apply -target`
2. `gcloud builds submit backend --config infra/cloudbuild.yaml` でイメージをビルドして push。`--tag` の簡易ビルドは旧式の docker ビルダーで動き、`backend/Dockerfile` の `FROM --platform=$BUILDPLATFORM` を解釈できず `failed to parse platform` で落ちるため、BuildKit を有効にした設定ファイルを使う。タグは `git rev-parse --short HEAD`。同じタグがすでにあれば省く。`backend/` に未コミットの変更があるときは `-dirty-<時刻>` を足す。足さないと、タグが同じままで Cloud Run に新しいリビジョンができない
3. `terraform apply -var image=<そのタグ>`
4. `POST /v1/transcriptions` を本文なしで呼び、HTTP 400 が返ることを確かめる

注意。

- 新しいプロジェクトで最初に実行すると、有効にしたばかりの Cloud Build API が反映される前に手順 2 が `PERMISSION_DENIED` で失敗することがある。1 分ほど待って、もう一度実行する
- 手順 4 が `/healthz` を使わないのは、Cloud Run の front end が `*.run.app` の `/healthz` を横取りして、コンテナに届く前に 404 を返すため。`/health` や `/v1/healthz` は通る

## 動作確認

デプロイしたサービスに合成した 4 人分の録音を投げて、話者が合っているかを見る（macOS と ffmpeg が要る）。

```sh
backend/scripts/smoke.sh "$(terraform -chdir=infra output -raw service_url)"
```

## サービスの URL

```sh
terraform -chdir=infra output -raw service_url
```

`https://insider-backend-951161180207.asia-northeast1.run.app`。アプリはこの URL を埋め込む。Cloud Run はもう 1 つ `https://insider-backend-dbcl3dgzza-an.a.run.app` も持つが、そちらは使わない。

## 手でコマンドを打つとき

`image` に既定値はない。必ず渡す。

```sh
terraform -chdir=infra plan -var image=asia-northeast1-docker.pkg.dev/hasu-play-ground/insider-game/backend:<タグ>
```

いま動いているイメージは `gcloud run services describe insider-backend --region asia-northeast1 --format='value(spec.template.spec.containers[0].image)'` で分かる。別のタグで apply するとそのイメージに差し替わる。

## 片付け

```sh
terraform -chdir=infra destroy -var image=unused
gcloud storage rm -r gs://hasu-play-ground-tfstate
```

destroy は Cloud Run、Artifact Registry（中のイメージごと）、ビルド用バケット、2 つの SA を消す。API は無効にしない。state のバケットは Terraform の管理外なので 2 行目で消す。

## CI

`infra/**` を触る PR と main への push で、`terraform fmt -check -recursive`、`terraform init -backend=false`、`terraform validate` を走らせる（`.github/workflows/infra.yml`）。plan と apply は CI では走らせない。
