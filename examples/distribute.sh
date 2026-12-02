#!/usr/bin/env bash
# 정본 폴더의 마크다운을 배포 폴더로 복사하고, 마지막에 MANIFEST.md(파일 수 + sha256)를 쓴다.
# 사용: examples/distribute.sh <정본 폴더> <배포 폴더>
# 규칙:
#  - 내용이 같은 파일은 다시 쓰지 않는다 (동기 도구가 충돌 사본을 만들지 않게). 목록도 같으면 다시 쓰지 않는다.
#  - 목록(MANIFEST.md)은 반드시 마지막에 쓴다. 받는 쪽은 목록이 있어야 전부 도착했다고 본다.
#  - 실패하면 멈춘다. 지문값 계산이 하나라도 실패하면 목록을 쓰지 않는다.
set -euo pipefail

usage() { echo "사용: $0 <정본 폴더> <배포 폴더>" >&2; exit 1; }
[ $# -eq 2 ] || usage
SRC="$1"; DEST="$2"
[ -d "$SRC" ] || { echo "정본 폴더가 없다: $SRC" >&2; exit 1; }

sha() {
  local out
  if command -v sha256sum >/dev/null 2>&1; then out="$(sha256sum "$1")"; else out="$(shasum -a 256 "$1")"; fi
  out="${out%% *}"
  [[ "$out" =~ ^[0-9a-f]{64}$ ]] || { echo "지문값 계산 실패: $1" >&2; return 1; }
  printf '%s\n' "$out"
}

# 배포 폴더 안에 심볼릭 링크가 있으면 폴더 밖 파일을 덮어쓸 수 있다. 그런 경로는 거부한다.
no_link_path() {
  local p="$1"
  while [ "$p" != "$DEST" ] && [ "$p" != "/" ] && [ "$p" != "." ]; do
    [ -L "$p" ] && { echo "심볼릭 링크라 거부한다: $p" >&2; return 1; }
    p="$(dirname "$p")"
  done
  [ -L "$DEST" ] && { echo "배포 폴더가 심볼릭 링크라 거부한다: $DEST" >&2; return 1; }
  return 0
}

# 배포 폴더 자체가 심볼릭 링크면 만들기 전에 거부한다.
[ -L "$DEST" ] && { echo "배포 폴더가 심볼릭 링크라 거부한다: $DEST" >&2; exit 1; }
mkdir -p "$DEST"
# 상위 경로에 링크가 있어도 실제 위치를 확정해 그 안에서만 쓴다. 실제 위치를 출력해 사람이 확인하게 한다.
DEST="$(cd -P "$DEST" && pwd)"
echo "배포 폴더 실제 위치: $DEST"
[ -L "$DEST/files" ] && { echo "심볼릭 링크라 거부한다: $DEST/files" >&2; exit 1; }
mkdir -p "$DEST/files"

# 같은 배포 폴더에 두 번 동시에 돌지 않게 잠근다 (mkdir은 한 번만 성공한다).
LOCK="$DEST/.distribute.lock"
mkdir "$LOCK" 2>/dev/null || { echo "다른 배포가 진행 중이다 (잠금: $LOCK)" >&2; exit 1; }
WORK="$(mktemp -d)"
trap 'rmdir "$LOCK" 2>/dev/null || true; rm -rf "$WORK"' EXIT

LIST="$WORK/list"
( cd "$SRC" && find . -type f -name '*.md' | sed 's|^\./||' | LC_ALL=C sort ) > "$LIST"
COUNT="$(wc -l < "$LIST" | tr -d ' ')"
[ "$COUNT" -gt 0 ] || { echo "대상 파일이 0개라 중단한다" >&2; exit 1; }

# 1. 새 목록을 먼저 임시로 만든다. 지문값 계산이 실패하면 여기서 멈춘다.
NEW="$WORK/MANIFEST.md"
{
  echo "# MANIFEST"
  echo "files: $COUNT"
} > "$NEW"
while IFS= read -r rel; do
  h="$(sha "$SRC/$rel")"
  printf '%s  %s\n' "$h" "$rel" >> "$NEW"
done < "$LIST"

# 2. 바뀐 파일을 찾는다.
CHANGED="$WORK/changed"; : > "$CHANGED"
while IFS= read -r rel; do
  no_link_path "$DEST/files/$rel"
  # 받을 자리에 폴더 같은 일반 파일이 아닌 것이 있으면 배포 구조가 깨진 것이다. 목록을 치우기 전에 멈춘다.
  if [ -e "$DEST/files/$rel" ] && [ ! -f "$DEST/files/$rel" ]; then
    echo "받을 자리가 일반 파일이 아니라 중단한다: $DEST/files/$rel" >&2; exit 1
  fi
  cmp -s "$SRC/$rel" "$DEST/files/$rel" 2>/dev/null || printf '%s\n' "$rel" >> "$CHANGED"
done < "$LIST"
WROTE="$(wc -l < "$CHANGED" | tr -d ' ')"

if [ "$WROTE" -eq 0 ] && [ -f "$DEST/MANIFEST.md" ] && cmp -s "$NEW" "$DEST/MANIFEST.md"; then
  echo "바뀐 것 없음 (새로 쓴 파일 0 / 전체 $COUNT). 목록도 그대로 둔다."
  exit 0
fi

# 3. 목록을 치우고 → 파일을 복사하고 → 목록을 마지막에 쓴다.
rm -f "$DEST/MANIFEST.md"   # 배포 도중에는 목록이 없다 = 아직 다 안 왔다
while IFS= read -r rel; do
  mkdir -p "$DEST/files/$(dirname "$rel")"
  no_link_path "$DEST/files/$rel"
  # 기존 파일에 바로 쓰지 않고 새 임시 파일에 쓴 뒤 이름을 바꾼다.
  # 기존 파일이 폴더 밖 파일과 하드 링크로 이어져 있어도 그 파일은 바뀌지 않는다.
  t="$(mktemp "$(dirname "$DEST/files/$rel")/.copy.XXXXXX")"
  cp "$SRC/$rel" "$t"
  mv -f "$t" "$DEST/files/$rel"
done < "$CHANGED"

TMP="$(mktemp "$DEST/.MANIFEST.XXXXXX")"
cp "$NEW" "$TMP"
mv "$TMP" "$DEST/MANIFEST.md"   # 마지막에 쓴다

echo "새로 쓴 파일 $WROTE / 전체 $COUNT, 목록: $DEST/MANIFEST.md"
echo "주의: 정본에서 지운 파일은 배포 폴더 files/에 남는다. 받는 쪽은 목록 기준으로 비교하므로 영향이 없지만, files/를 통째로 복사하면 '여기에만 있음'으로 보인다."
