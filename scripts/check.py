# -*- coding: utf-8 -*-
"""공개 전 노출 검사.

저장소 루트에서 실행한다:  python3 scripts/check.py
- git이 추적하는 글 파일(그리고 아직 추적하지 않은 새 파일)을 모두 훑는다.
- local.md(금지 낱말 목록, git 무시 대상)가 없거나 비어 있으면 FAIL이다.
- FAIL이 하나라도 있으면 종료 코드 1. WARN은 사람이 보고 판단한다.
이 검사는 정해진 형식만 잡는다. 통과해도 `git diff`를 사람이 한 번 읽는다.
"""
import html
import os
import re
import subprocess
import sys
import unicodedata

ROOT = os.getcwd()
ZERO_WIDTH = re.compile("[­​‌‍⁠﻿]")
DASHES = re.compile("[‐‑‒–—―−]")

results = []  # (level, message)


def add(level, msg):
    if (level, msg) not in results:
        results.append((level, msg))


def flat(text):
    """전각 문자·폭 없는 글자·여러 대시·HTML 문자 참조를 한 형태로 맞춘다."""
    text = unicodedata.normalize("NFKC", html.unescape(text))
    text = ZERO_WIDTH.sub("", text)
    return DASHES.sub("-", text)


def squash(s):
    return re.sub(r"\s+", "", flat(s)).lower()


HAS_COMMITS = subprocess.run(["git", "rev-parse", "--verify", "-q", "HEAD"], cwd=ROOT,
                             capture_output=True, check=False).returncode == 0


def git(*args):
    if args and args[0] == "log" and not HAS_COMMITS:
        return ""  # 첫 커밋 전에는 이력이 없다. 커밋 뒤에 다시 돌려 이력을 검사한다
    out = subprocess.run(["git", "-c", "core.quotepath=false", *args], cwd=ROOT,
                         capture_output=True, text=True, encoding="utf-8", errors="replace", check=False)
    if out.returncode != 0:
        add("FAIL", "git " + " ".join(args) + " 실패 - 이 검사의 일부가 돌지 않았다: " + out.stderr.strip()[:120])
        return ""
    return out.stdout


# 1. 검사 대상: 추적 중인 파일 + 추적하지 않은 새 파일(무시 규칙 대상 제외)
listed = git("ls-files", "-z", "--cached", "--others", "--exclude-standard").split("\0")
targets, texts = [], {}
for path in [p for p in listed if p]:
    full = os.path.join(ROOT, path)
    if path in texts:
        continue
    if not os.path.isfile(full):
        add("WARN", f"{path}: 목록에는 있는데 열 수 없음 - 사람이 확인")
        continue
    try:
        with open(full, encoding="utf-8") as f:
            texts[path] = f.read()
        targets.append(path)
    except UnicodeDecodeError:
        add("WARN", f"{path}: 글 파일이 아니라 내용 검사를 건너뜀 - 사람이 확인")
if not targets:
    add("FAIL", "검사할 파일이 0개 - git 저장소 루트에서 실행했는지 확인")

# 2. 형식 검사. 이 파일 자신이 걸리지 않게 경로 낱말은 쪼개서 적는다
SEP = r"\s*[-./·_]?\s*"
COUNTER = r"(?!\s*(건|명|개|회|줄|곳|쪽|번))"
UNIX_HOME = "/" + "Users" + "/"
WIN_HOME = "C:" + r"[\\/]" + "Users"
LINUX_HOME = "/" + "home" + "/"
patterns = [
    (rf"((?<!\d)\+?\s*82{SEP}(\(\s*0\s*\))?\s*\(?\s*0?1[016789]\s*\)?|\(?\s*01[016789]\s*\)?){SEP}\d{{3,4}}{SEP}\d{{4}}", "휴대폰 번호"),
    (rf"((?<!\d)\+?\s*82{SEP}\(?\s*0?\s*\d{{1,2}}\s*\)?|\(?\s*0\d{{1,2}}\s*\)){SEP}\d{{3,4}}{SEP}\d{{4}}", "전화번호"),
    (rf"(?<!\d)0\d{{1,2}}{SEP}\d{{3,4}}{SEP}\d{{4}}(?!\d)", "전화번호"),
    (r"(?<![\d,.])0[2-6]\d{7,9}(?![\d,.])", "전화번호(구분자 없음)"),
    (r"(?<!\d)\d{6}\s*-?\s*[1-8]\d{6}(?!\d)", "주민등록번호 형태"),
    (r"[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}", "메일 주소"),
    (r"(?i)[A-Za-z0-9._%+-]+\s*(\(at\)|\[at\])\s*[A-Za-z0-9.-]+", "감춘 메일 주소"),
    (re.escape(UNIX_HOME) + r"\S*", "개인 폴더 절대 경로(mac)"),
    (WIN_HOME + r"\S*", "개인 폴더 절대 경로(windows)"),
    (re.escape(LINUX_HOME) + r"\S+", "개인 폴더 절대 경로(linux)"),
    (r"\d{1,3}(,\d{3})+\s*원", "금액(원)"),
    (r"\d{4,}\s*원", "금액(원)"),
    (r"\d[\d,.]*\s*(백\s*만|천\s*만|만)\s*원", "금액(만 단위)"),
    (rf"\d[\d,.]*\s*(백\s*만|천\s*만){COUNTER}", "금액(백만·천만 단위)"),
    (rf"\d[\d,.]*\s*억{COUNTER}", "금액(억 단위)"),
    (r"(?i)\d[\d,]*\s*(KRW|USD|원화)", "금액(통화 표기)"),
]
warn_patterns = [
    (r"(?<![\d,.])\d{1,3}(,\d{3})+(?![\d,])", "쉼표 낀 큰 숫자 - 금액이 아닌지 확인"),
    (r"(?i)(\$\s*(\d{1,3}(,\d{3})+|\d{3,})|(KRW|USD)\s*\d[\d,]*)", "외화 금액일 수 있음"),
    (r"\b[0-9a-f]{40}\b", "커밋 해시(40자)일 수 있음"),
    (r"(?<![\w/])[0-9a-f]{7,10}(?![\w/])(?=.*커밋)", "커밋 해시일 수 있음"),
]
NOREPLY = re.compile(r"^(noreply@anthropic\.com|[A-Za-z0-9+._-]+@users\.noreply\.github\.com)$", re.I)


def scan(label, text, allow_noreply=False):
    t = flat(text)
    for pat, name in patterns:
        for m in re.finditer(pat, t):
            found = m.group(0).strip()
            if name == "메일 주소" and allow_noreply and NOREPLY.match(found):
                continue
            add("FAIL", f"{label}: {name} 의심 「{found[:40]}」")
    for pat, name in warn_patterns:
        for m in re.finditer(pat, t):
            add("WARN", f"{label}: {name} 「{m.group(0).strip()[:40]}」")


for p in targets:
    scan(p, texts[p])
scan("파일 이름", "\n".join(targets))

# 3. local.md 금지 낱말 - 없거나 비어 있으면 FAIL
local = os.path.join(ROOT, "local.md")
banned = []
if os.path.exists(local):
    with open(local, encoding="utf-8") as f:
        for line in f:
            s = line.strip()
            if not s or s.startswith("#"):
                continue
            s = re.sub(r"^[-*]\s+", "", s)
            if squash(s):
                banned.append(s)
    if banned:
        print(f"금지 낱말 {len(banned)}개로 검사함")
    else:
        add("FAIL", "local.md에 쓸 수 있는 금지 낱말이 0개 - 금지 낱말 검사가 비어 있다")
else:
    add("FAIL", "local.md가 없어 금지 낱말 검사가 돌지 않았다 - local.example.md를 복사해 채운다")

# 지난 커밋의 메시지와 파일 내용까지 본다. 지금 파일에서 지운 낱말도 이력에 남아 있으면 공개된다.
# 작성자 이름 칸은 보지 않는다 - 공개 저장소에서는 계정 이름이 어차피 보인다.
commit_text = squash(git("log", "-p", "--format=%B"))
names = squash("\n".join(targets))
for word in banned:
    key = squash(word)
    for p in targets:
        if key in squash(texts[p]):
            add("FAIL", f"{p}: 금지 낱말 「{word}」")
    if key in names:
        add("FAIL", f"파일 이름: 금지 낱말 「{word}」")
    if key in commit_text:
        add("FAIL", f"지난 커밋(메시지·파일 내용): 금지 낱말 「{word}」 - 공개하면 이력으로 보인다")

# 4. 커밋 메시지·작성자에 들어간 형식(서명용 noreply 주소는 허용)
scan("커밋 메시지", git("log", "--format=%B"), allow_noreply=True)
authors = {a for a in git("log", "--format=%ae %ce").split() if a}
for a in sorted(authors):
    if not NOREPLY.match(a):
        add("WARN", "커밋 작성자 메일이 공개용(noreply)이 아님 - 공개 저장소에 그대로 보인다. 올리기 전 사람이 판단")

# 5. local.md가 git에 올라가 있지 않은가
if "local.md" in git("ls-files", "-z").split("\0"):
    add("FAIL", "local.md가 git에 추적되고 있음 - 공개됨")
if git("log", "--all", "--format=%h", "--", "local.md").strip():
    add("FAIL", "local.md가 커밋 이력에 들어간 적이 있음 - 이력에서 지워야 한다")

fails = [r for r in results if r[0] == "FAIL"]
for level, msg in sorted(results, key=lambda r: r[0]):
    print(f"[{level}] {msg}")
print(f"FAIL {len(fails)} / WARN {len(results) - len(fails)}")
sys.exit(1 if fails else 0)
