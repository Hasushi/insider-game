#!/usr/bin/env bash
# Generates a synthetic 4-speaker Insider quiz with macOS `say`.
# Output: <out>/voice_{0..3}.m4a (roll-call samples) and <out>/quiz.m4a.
set -euo pipefail
out=${1:?usage: make-fixture.sh <outdir>}
mkdir -p "$out"; tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
voice() { case $1 in 0) echo "Kyoko";; 1) echo "Eddy (Japanese (Japan))";; 2) echo "Grandpa (Japanese (Japan))";; 3) echo "Flo (Japanese (Japan))";; esac; }
enc() { ffmpeg -loglevel error -y -i "$1" -ac 1 -ar 16000 -c:a aac -b:a 32k "$2"; }
samples=("田中です。ゲームマスターをやります。" "佐藤です。よろしくお願いします。" "鈴木です。よろしくお願いします。" "高橋です。よろしくお願いします。")
for i in 0 1 2 3; do say -v "$(voice $i)" -o "$tmp/s$i.aiff" "${samples[$i]}"; enc "$tmp/s$i.aiff" "$out/voice_$i.m4a"; done
lines=(
"1|それは食べ物ですか？" "0|はい。" "2|それは甘いですか？" "0|いいえ。" "3|それは野菜ですか？" "0|はい。"
"1|それは赤いですか？" "0|はい。" "2|サラダに入れますか？" "0|はい。" "3|わかった、トマトですか？" "0|正解です！")
list="$tmp/list.txt"; : > "$list"; n=0
say -v Kyoko -o "$tmp/gap.aiff" "[[slnc 700]]"
for l in "${lines[@]}"; do s=${l%%|*}; t=${l#*|}; say -v "$(voice $s)" -o "$tmp/l$n.aiff" "$t"
  echo "file '$tmp/l$n.aiff'" >> "$list"; echo "file '$tmp/gap.aiff'" >> "$list"; n=$((n+1)); done
ffmpeg -loglevel error -y -f concat -safe 0 -i "$list" -ac 1 -ar 16000 -c:a aac -b:a 32k "$out/quiz.m4a"
