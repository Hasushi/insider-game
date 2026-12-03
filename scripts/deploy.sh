#!/usr/bin/env bash
# バックエンドを Cloud Run にデプロイする。何度実行しても同じ状態に収束する。
#
#   1. 土台（API、Artifact Registry、ビルド用の SA とバケット）だけを terraform apply
#   2. backend/ を Cloud Build でビルドして push（同じタグがあればスキップ）
#   3. terraform apply -var image=<そのタグ>
#   4. 本物のバックエンドが応答していることを確かめる
#
# gcloud のアカウントは呼び出し側が CLOUDSDK_CORE_ACCOUNT で渡す。
# Terraform は Application Default Credentials を使う。
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)

export CLOUDSDK_CORE_PROJECT="${CLOUDSDK_CORE_PROJECT:-hasu-play-ground}"
project="$CLOUDSDK_CORE_PROJECT"
region=asia-northeast1

# infra/ の build.tf と iam.tf と registry.tf の名前に合わせる
builder_sa="projects/${project}/serviceAccounts/insider-builder@${project}.iam.gserviceaccount.com"
build_bucket="gs://${project}-build-source"
repo="${region}-docker.pkg.dev/${project}/insider-game"

log() { printf '==> %s\n' "$*"; }

for cmd in terraform gcloud git curl; do
  command -v "$cmd" >/dev/null || { echo "${cmd} が見つからない" >&2; exit 1; }
done
[[ -f "${root}/backend/Dockerfile" ]] || { echo "backend/Dockerfile がない。backend のブランチを取り込んでから実行する" >&2; exit 1; }

# 未コミットの変更があるときは、同じ sha のタグを上書きして
# Cloud Run に新しいリビジョンが作られなくなるのを避けるため、時刻を足す
tag=$(git -C "$root" rev-parse --short HEAD)
if [[ -n "$(git -C "$root" status --porcelain -- backend)" ]]; then
  tag="${tag}-dirty-$(date +%Y%m%d%H%M%S)"
fi
image="${repo}/backend:${tag}"

tf() { terraform -chdir="${root}/infra" "$@"; }
tf_vars=(-input=false -var "project_id=${project}" -var "image=${image}")

log "project=${project} image=${image}"

log "1/4 土台を作る（terraform init と targeted apply）"
tf init -input=false
tf apply -auto-approve "${tf_vars[@]}" \
  -target=google_project_service.apis \
  -target=google_artifact_registry_repository.insider_game \
  -target=google_service_account.builder \
  -target=google_artifact_registry_repository_iam_member.builder_push \
  -target=google_storage_bucket.build_source \
  -target=google_storage_bucket_iam_member.builder_source \
  -target=google_storage_bucket_iam_member.builder_logs

log "2/4 イメージをビルドして push する"
if gcloud artifacts docker images describe "$image" >/dev/null 2>&1; then
  log "同じタグのイメージがあるのでビルドを省く"
else
  gcloud builds submit "${root}/backend" \
    --config "${root}/infra/cloudbuild.yaml" \
    --substitutions "_IMAGE=${image}" \
    --service-account "$builder_sa" \
    --gcs-source-staging-dir "${build_bucket}/source" \
    --gcs-log-dir "${build_bucket}/logs"
fi

log "3/4 terraform apply"
tf apply -auto-approve "${tf_vars[@]}"

url=$(tf output -raw service_url)
log "4/4 ${url} の応答を確かめる"
# Cloud Run の front end は run.app の /healthz を横取りして 404 を返す（コンテナには届かない）。
# 代わりに docs/api.md の契約どおり、本文のない POST が 400 で拒否されることを見る。
# 別のイメージ（404 や 405）や起動失敗（5xx）ならここで落ちる。
body=$(mktemp)
trap 'rm -f "$body"' EXIT
code=""
for _ in 1 2 3 4 5; do
  code=$(curl -sS --max-time 30 -o "$body" -w '%{http_code}' -X POST "${url}/v1/transcriptions" || true)
  [[ "$code" == 400 ]] && break
  sleep 3
done
echo "POST ${url}/v1/transcriptions -> HTTP ${code}"
cat "$body"
echo
[[ "$code" == 400 ]] || { echo "期待は HTTP 400" >&2; exit 1; }

log "完了 ${url}"
