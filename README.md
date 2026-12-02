# 에이전트 운영 사례집

한 사람이 Claude Code 세션 여러 개를 컴퓨터 세 대에서 동시에 돌릴 때, 어떤 규칙과 장치로 일을 관리했는지 적은 사례집이다. 실제로 겪은 사고와 그 대책을 중심으로 쓰고, 따라 해 볼 수 있는 작은 예제를 함께 둔다.

## 왜 만들었나

세션이 하나일 때는 사람이 모든 것을 기억할 수 있다. 세션이 여러 개이고 컴퓨터가 여러 대가 되면 다음 문제가 생긴다.

- 어느 컴퓨터의 규칙이 최신인지 아무도 모른다.
- 한 세션이 다른 세션에 일을 넘겼는데, 상대가 받았는지 알 수 없다.
- 세션이 "끝났다"고 말해도 정말 끝났는지 확인할 방법이 없다.

이 사례집은 위 세 문제를 어떻게 줄였는지 보여 준다. 핵심 생각은 하나다. **"했다"는 말을 믿지 말고, 확인할 수 있는 흔적(파일, 지문값, 명령 출력)으로 확인한다.**

## 누가 읽으면 좋은가

- 여러 AI 에이전트 세션을 운영하는 개발자
- AI로 일하는 체계를 어떻게 설계했는지 보고 싶은 채용 담당자

## 사례 3개

| 번호 | 사례 | 한 줄 요약 |
|---|---|---|
| 1 | [규칙 배포](cases/01-rule-distribution.md) | 정본(기준이 되는 원본)을 가진 컴퓨터 한 대에서 나머지 두 대로 규칙을 보내고, 같은 내용이 도착했는지 지문값으로 확인한다 |
| 2 | [세션 간 전달](cases/02-session-delivery.md) | 파일이 정본이고 메시지는 알림일 뿐이다. 받았는지는 폴더 위치로 판단한다 |
| 3 | [두 검토자 검증과 자체 감사](cases/03-two-reviewers-and-self-audit.md) | 서로 다른 검토자 두 명이 모두 통과해야 하고, 각 세션이 매주 스스로 점검한다 |

## 읽는 법

1. 먼저 이 문서의 "운영 환경 한눈에 보기"를 읽는다.
2. 사례는 번호 순서를 권한다. 각 사례는 같은 순서로 쓰여 있다: 문제, 설계, 실제 사고와 대책, 따라 하는 법.
3. 바로 써 보고 싶으면 `examples/` 폴더로 간다.

## 운영 환경 한눈에 보기

```mermaid
flowchart LR
  P[사람] --> K[관제 세션]
  K --> W[업무 세션]
  K --> I[개인 프로젝트 세션]
  K -. 규칙 배포 .-> A[컴퓨터 A: 정본]
  A --> B[컴퓨터 B: 업무용]
  A --> C[컴퓨터 C: 항상 켜 둔 컴퓨터]
```

- 컴퓨터 A: 주로 쓰는 컴퓨터. 규칙의 정본이 있다.
- 컴퓨터 B: 업무용 컴퓨터. 규칙을 받아 간다.
- 컴퓨터 C: 항상 켜 두는 컴퓨터. 사람 없이 도는 작업과 실시간 작업을 맡는다.
- 관제 세션: 다른 세션이 규칙을 지키는지 감사하고 일을 나눠 준다. 정책의 내용을 정하는 것은 사람이다.
- 업무 세션, 개인 프로젝트 세션: 각자 맡은 프로젝트의 메인 세션이다.

## 폴더 구성

```
cases/      사례 글 3개
examples/   바로 실행해 볼 수 있는 예제
  distribute.sh, compare.sh   규칙 배포와 비교
  mailbox/README.md           우편함 폴더 규칙
  review-rubric.md            두 검토자용 채점 기준 예시
scripts/check.py              공개 전 노출 검사
local.example.md              금지 낱말 목록의 형식 (실제 목록 local.md는 올리지 않는다)
```

## 공개 전 노출 검사

이 저장소는 올리기 전에 `python3 scripts/check.py`를 돌린다. 전화번호, 메일, 개인 폴더 경로, 금액 형식과 금지 낱말 목록(`local.md`)을 찾는다. 금지 낱말 목록이 없으면 검사가 실패한다. 목록 자체는 공개하지 않는다.

## 한계

- 사례는 한 사람이 운영한 환경에서 나온 것이다. 팀 환경에서는 권한 부분을 다시 설계해야 한다.
- 예제는 개념을 보여 주는 작은 스크립트다. 운영에 그대로 쓰기 전에 읽고 시험한다.
- 숫자는 실제 기록에서 가져왔지만 작은 표본이다. 일반적인 수치로 읽지 않는다.

## English summary

**What this is.** A casebook from one person running many Claude Code sessions across three computers (a main machine, a work machine, and an always-on machine) with a small governance layer on top. It documents three cases, each with the problem, the design, the real incidents, and how to reproduce it. Text is in Korean; small runnable examples are included.

**Core idea.** Do not trust "done". Trust evidence you can check: a file in a known place, a sha256 fingerprint, a command output.

**Case 1, rule distribution.** One machine holds the canonical rule files. A script copies the markdown into a synced folder and writes a `MANIFEST` (file count plus sha256 per file) as the last step. Each receiving machine runs a compare script that reports same / differ / missing / only-here and changes nothing. Overwriting happens only after a human reads the differences. Files edited locally on a receiver are sent back for review, never silently overwritten. Spread is proven when the receiver reports fingerprints equal to the canonical ones. Incidents: the sync tool silently skipped 8 of 56 files for about 30 hours (fix: manifest written last plus receiver check, and restart the sender app instead of waiting); a receiver showed 78 differences when "3 changed" was announced apparently because earlier releases had piled up on that machine, and 10 of them were files the receiver had deliberately kept (fix: every count states its baseline).

**Case 2, session-to-session delivery.** Files are the source of truth; chat messages are only notices. Each receiver has a mailbox folder. Unread means the file is still in the folder; read means it was moved to `_read/`. Files are never deleted and never appended to: write a new file instead. Across machines the mailbox is not synced, so the sender commits a relay folder and pushes. Incident: a notice arrived before the file existed, because a safety check blocked the file write while the notice in the same step went out (fix: do not bundle the write and the notice; confirm the file exists, then send the notice).

**Case 3, two reviewers and self-audit.** Two independent reviewers, using the same rubric and different models to avoid shared bias, must both pass; at most three rounds, then escalate to a human. Each main session also runs a weekly self-audit: mailbox count, a sample of three "done" claims re-run with real command output, and rule-versus-reality checks. The oversight session re-runs one sample. Incident: an audit found that a publishing procedure called a review command that pushes as soon as both reviewers pass, which would have published before the human approval step; it was caught before anything was pushed.

**Try it.** `examples/distribute.sh` and `examples/compare.sh` implement the manifest flow in plain bash. `examples/mailbox/README.md` describes the folder rules. `examples/review-rubric.md` is a sample rubric. `scripts/check.py` is a pre-publication exposure checker.

**Limits.** Single-operator environment, small samples, examples are illustrative.
