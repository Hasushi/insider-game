#!/usr/bin/env bash
# Posts two synthetic quizzes to <base-url>/v1/transcriptions and checks each result.
#   speakers: the 4-speaker quiz. Passes when the response is 200 and at least 10 of the
#             12 expected speakers appear in order.
#   silence:  the same roll-call voices with 20 s of silence as the quiz. Passes when the
#             response is 200 with no segments, so nothing was invented.
# Needs macOS (`say`), ffmpeg, curl and python3. Set ID_TOKEN to send `Authorization: Bearer`.
# Runs both cases and exits non-zero if either fails.
set -euo pipefail
base=${1:?usage: smoke.sh <base-url>}
base=${base%/}
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

"$here/make-fixture.sh" "$tmp"
ffmpeg -loglevel error -y -f lavfi -i anullsrc=r=16000:cl=mono -t 20 -c:a aac -b:a 32k "$tmp/silence.m4a"

players='[{"name":"田中","master":true},{"name":"佐藤","master":false},{"name":"鈴木","master":false},{"name":"高橋","master":false}]'
voices=(--form-string "players=$players")
for i in 0 1 2 3; do voices+=(-F "voice_$i=@$tmp/voice_$i.m4a;type=audio/mp4"); done
if [[ -n "${ID_TOKEN:-}" ]]; then voices+=(-H "Authorization: Bearer $ID_TOKEN"); fi

# check <case> <quiz-file>: posts the roll-call voices with <quiz-file> as the quiz and checks the response.
check() {
  echo "== $1: POST $base/v1/transcriptions"
  local meta status
  meta=$(curl -sS --max-time 600 -o "$tmp/$1.json" -w '%{http_code} %{time_total}' \
    "${voices[@]}" -F "quiz=@$2;type=audio/mp4" "$base/v1/transcriptions") || true
  status=${meta%% *}
  echo "status=$status time=${meta##* }s"
  if [[ "$status" != 200 ]]; then
    cat "$tmp/$1.json" 2>/dev/null; echo
    return 1
  fi

  python3 - "$1" "$tmp/$1.json" <<'PY'
import json, sys

case, path = sys.argv[1], sys.argv[2]
names = ["田中", "佐藤", "鈴木", "高橋"]
segments = json.load(open(path))["segments"]

prev = 0
for s in segments:
    speaker, offset = s["speaker"], s["offsetSec"]
    assert speaker is None or (type(speaker) is int and 0 <= speaker < len(names)), f"bad speaker {speaker!r}"
    assert type(offset) is int and offset >= prev, f"offsetSec decreased or is not an integer: {offset!r}"
    assert isinstance(s["text"], str), "text is not a string"
    prev = offset
    print(f"{offset:>4}s  {names[speaker] if speaker is not None else '不明'}  {s['text']}")

if case == "silence":
    print(f"segments={len(segments)} want 0")
    sys.exit(0 if not segments else 1)

expected = [1, 0, 2, 0, 3, 0, 1, 0, 2, 0, 3, 0]
actual = [s["speaker"] for s in segments]
lcs = [[0] * (len(actual) + 1) for _ in range(len(expected) + 1)]
for i, e in enumerate(expected):
    for j, a in enumerate(actual):
        lcs[i + 1][j + 1] = lcs[i][j] + 1 if e == a else max(lcs[i][j + 1], lcs[i + 1][j])
matched = lcs[-1][-1]
print(f"segments={len(segments)} expected speakers matched in order={matched}/{len(expected)}")
sys.exit(0 if matched >= 10 else 1)
PY
}

failed=()
check speakers "$tmp/quiz.m4a" || failed+=(speakers)
check silence "$tmp/silence.m4a" || failed+=(silence)
if [[ ${#failed[@]} -gt 0 ]]; then
  echo "FAIL: ${failed[*]}"
  exit 1
fi
echo "PASS: speakers silence"
