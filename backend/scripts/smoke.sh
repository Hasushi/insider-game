#!/usr/bin/env bash
# Posts the synthetic 4-speaker quiz to <base-url>/v1/transcriptions and checks the result.
# Needs macOS (`say`), ffmpeg, curl and python3. Set ID_TOKEN to send `Authorization: Bearer`.
# Exits non-zero unless the response is 200 and at least 10 of the 12 expected speakers
# appear in order.
set -euo pipefail
base=${1:?usage: smoke.sh <base-url>}
base=${base%/}
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

"$here/make-fixture.sh" "$tmp"

players='[{"name":"田中","master":true},{"name":"佐藤","master":false},{"name":"鈴木","master":false},{"name":"高橋","master":false}]'
args=(--form-string "players=$players" -F "quiz=@$tmp/quiz.m4a;type=audio/mp4")
for i in 0 1 2 3; do args+=(-F "voice_$i=@$tmp/voice_$i.m4a;type=audio/mp4"); done
if [[ -n "${ID_TOKEN:-}" ]]; then args+=(-H "Authorization: Bearer $ID_TOKEN"); fi

echo "POST $base/v1/transcriptions"
meta=$(curl -sS --max-time 600 -o "$tmp/response.json" -w '%{http_code} %{time_total}' "${args[@]}" "$base/v1/transcriptions")
status=${meta%% *}
echo "status=$status time=${meta##* }s"
if [[ "$status" != 200 ]]; then
  cat "$tmp/response.json"; echo
  exit 1
fi

python3 - "$tmp/response.json" <<'PY'
import json, sys

names = ["田中", "佐藤", "鈴木", "高橋"]
expected = [1, 0, 2, 0, 3, 0, 1, 0, 2, 0, 3, 0]
segments = json.load(open(sys.argv[1]))["segments"]

prev = 0
for s in segments:
    speaker, offset = s["speaker"], s["offsetSec"]
    assert speaker is None or (type(speaker) is int and 0 <= speaker < len(names)), f"bad speaker {speaker!r}"
    assert type(offset) is int and offset >= prev, f"offsetSec decreased or is not an integer: {offset!r}"
    assert isinstance(s["text"], str), "text is not a string"
    prev = offset
    print(f"{offset:>4}s  {names[speaker] if speaker is not None else '不明'}  {s['text']}")

actual = [s["speaker"] for s in segments]
lcs = [[0] * (len(actual) + 1) for _ in range(len(expected) + 1)]
for i, e in enumerate(expected):
    for j, a in enumerate(actual):
        lcs[i + 1][j + 1] = lcs[i][j] + 1 if e == a else max(lcs[i][j + 1], lcs[i + 1][j])
matched = lcs[-1][-1]
print(f"segments={len(segments)} expected speakers matched in order={matched}/{len(expected)}")
sys.exit(0 if matched >= 10 else 1)
PY
