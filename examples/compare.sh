#!/usr/bin/env bash
# 받는 쪽 비교 스크립트. 아무 파일도 고치지 않는다. 차이만 출력한다.
# 사용: examples/compare.sh <MANIFEST.md 경로> <이 컴퓨터의 규칙 폴더>
# 종료 코드: 0 = 전부 같음, 1 = 차이 있음,
#            2 = 비교할 수 없음 (목록이 없거나 깨짐 — 아직 다 안 도착했을 수 있다 — 또는 인자·폴더가 잘못됨)
set -euo pipefail

usage() { echo "사용: $0 <MANIFEST.md 경로> <이 컴퓨터의 규칙 폴더>" >&2; exit 2; }
[ $# -eq 2 ] || usage
MANIFEST="$1"; LOCAL="$2"
[ -d "$LOCAL" ] || { echo "규칙 폴더가 없다: $LOCAL" >&2; exit 2; }
LOCAL="$(cd -P "$LOCAL" && pwd)"   # 실제 위치로 확정한다. 비교는 이 폴더 안에서만 한다

sha() {
  local out
  if command -v sha256sum >/dev/null 2>&1; then out="$(sha256sum "$1")" || return 1; else out="$(shasum -a 256 "$1")" || return 1; fi
  out="${out%% *}"
  [[ "$out" =~ ^[0-9a-f]{64}$ ]] || return 1
  printf '%s\n' "$out"
}
# 경로의 어느 단계든 심볼릭 링크면 폴더 밖을 읽을 수 있다. 그런 경로를 찾는다.
has_link() {
  local p="$LOCAL/$1"
  while [ "$p" != "$LOCAL" ]; do
    [ -L "$p" ] && return 0
    p="$(dirname "$p")"
  done
  return 1
}
broken() { echo "목록이 깨졌다: $1" >&2; exit 2; }

[ -f "$MANIFEST" ] || { echo "목록이 없다. 아직 다 도착하지 않았을 수 있다. 보낸 쪽에 확인한다." >&2; exit 2; }
WANT_N="$(sed -n 's/^files: *//p' "$MANIFEST" | head -1)"
[[ "$WANT_N" =~ ^[1-9][0-9]*$ ]] || broken "files: 줄이 없거나 1 이상의 숫자가 아니다"

same=0; diff=0; missing=0; rows=0
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
D="$WORK/diff"; M="$WORK/missing"; W="$WORK/want"; : > "$D"; : > "$M"; : > "$W"

lineno=0; seen_files=0
while IFS= read -r line || [ -n "$line" ]; do
  lineno=$((lineno + 1))
  case "$line" in
    "" | "# MANIFEST") continue ;;
    "files: "*) seen_files=$((seen_files + 1)); [ "$seen_files" -eq 1 ] || broken "files: 줄이 두 번 있다"; continue ;;
  esac
  # 형식: <64자리 16진수><공백 2칸><상대 경로>
  [[ "$line" =~ ^([0-9a-f]{64})\ \ (.+)$ ]] || broken "${lineno}번째 줄 형식이 다르다"
  hash="${BASH_REMATCH[1]}"; path="${BASH_REMATCH[2]}"
  case "/$path/" in */../*|*/./*) broken "${lineno}번째 줄 경로에 . 또는 .. 이 있다" ;; esac
  case "$path" in /*) broken "${lineno}번째 줄 경로가 절대 경로다" ;; esac
  grep -Fxq -- "$path" "$W" && broken "${lineno}번째 줄 경로가 중복이다: $path"
  printf '%s\n' "$path" >> "$W"
  rows=$((rows + 1))
  if has_link "$path"; then diff=$((diff+1)); echo "$path (경로에 심볼릭 링크가 있어 비교하지 않음)" >> "$D"
  elif [ ! -f "$LOCAL/$path" ]; then missing=$((missing+1)); echo "$path" >> "$M"
  else
    got="$(sha "$LOCAL/$path")" || { echo "지문값을 계산하지 못했다(읽기 권한 등): $path" >&2; exit 2; }
    if [ "$got" = "$hash" ]; then same=$((same+1)); else diff=$((diff+1)); echo "$path" >> "$D"; fi
  fi
done < "$MANIFEST"

[ "$rows" -eq "$WANT_N" ] || broken "목록 줄 수($rows)가 files: 값($WANT_N)과 다르다"

ONLY="$(cd "$LOCAL" && find . -type f -name '*.md' | sed 's|^\./||' | LC_ALL=C sort | LC_ALL=C comm -23 - <(LC_ALL=C sort "$W"))"
only=0; [ -n "$ONLY" ] && only="$(printf '%s\n' "$ONLY" | wc -l | tr -d ' ')"

echo "기준: 목록 $WANT_N개"
echo "같음 $same / 다름 $diff / 여기에 없음 $missing / 여기에만 있음 $only"
[ "$diff" -eq 0 ]    || { echo "--- 다름 (덮어쓰기 전에 차이를 읽는다)"; cat "$D"; }
[ "$missing" -eq 0 ] || { echo "--- 여기에 없음"; cat "$M"; }
[ "$only" -eq 0 ]    || { echo "--- 여기에만 있음 (이 컴퓨터에서 고친 것이면 정본 쪽으로 보낸다)"; printf '%s\n' "$ONLY"; }
[ $((diff + missing + only)) -eq 0 ] || exit 1
