---
name: start
description: This skill should be used when the user invokes "/naver-like-sdd:start" or asks to "SDD로 진행해줘", "naver-like-sdd로 해줘", "SDD 방식으로 이어서 해줘", "스펙 기준으로 다음 단계 진행해줘" without naming which step to run. It picks exactly one skill (spec, decide, wrap, or another installed skill) and hands off; it does not write specs, record decisions, or implement. Not for requests that already describe writing a spec, recording a decision, or wrapping up.
argument-hint: "[요청]"
---

# 진입점

요청과 프로젝트 상태를 보고 처리할 스킬 하나를 골라 넘긴다. 이 스킬은 문서를 쓰거나 결정을 기록하거나 코드를 고치지 않는다.

요청: $ARGUMENTS

판단 기준은 `${CLAUDE_PLUGIN_ROOT}/shared/routing.md`(라우팅 표)와 `${CLAUDE_PLUGIN_ROOT}/shared/core-rules.md`다. 이미 컨텍스트에 있으면 다시 읽지 않는다.

## 상태 확인
필요한 만큼만 확인한다.
- 주입된 "진행 중인 스펙" 목록(없으면 `specs/*/plan.md` 머리말의 상태)과 요청에 해당하는 스펙
- 그 스펙의 `decisions.md`에 남은 `선택 대기`, `유효 (재논의)`
- `plan.md` 단계의 체크 여부(`[ ]`/`[x]`), 같은 폴더의 `tasks.md` 유무
- 스펙 이후의 코드 변경(git으로 알 수 있으면)

## 넘길 곳
위에서부터 처음 맞는 줄을 따른다. "해당 스펙"은 요청과 관련된 `진행중` 스펙이다.

| 요청 또는 상태 | 넘길 곳 |
|---|---|
| 결정의 추가, 확정, 번복, 재논의를 요청 | `naver-like-sdd:decide` |
| 해당 스펙이 있고 마무리, PR 전 점검, 스펙과 코드 대조를 요청하거나 구현이 끝났다고 함 | `naver-like-sdd:wrap` |
| 해당 스펙이 없는 마무리, PR 전 점검 | 라우팅 표의 브랜치 정리 스킬. 없으면 넘길 곳 없음 |
| 의도나 결정이 남지 않는 사소한 작업(오타, 문구 수정 등) | 넘길 곳 없음 |
| 해당 스펙이 없거나 진행 중인 스펙과 무관한 새 작업, 기존 문서의 변환, 진행 중인 스펙의 의도·범위·완료 기준 변경 | `naver-like-sdd:spec` |
| 요청이 `보류`나 `완료` 스펙을 가리킴 | 다시 열지 새 스펙으로 할지 묻고 멈춘다 |
| 구현 전(`tasks.md` 없음, 체크된 단계 없음, 스펙 이후 코드 변경 없음)이고 대화에서 사용자의 확인이 드러나지 않음 | 범위, 완료 기준, 결정 목록과 `선택 대기`·`미정` 항목을 요약해 확인을 요청하고 멈춘다 |
| 다음 단계가 의존하는 결정이 `선택 대기`나 `유효 (재논의)` | 그 항목과 추천을 보여 주고 멈춘다. 답은 `naver-like-sdd:decide`로 기록한다 |
| `plan.md`의 모든 단계가 `[x]` | `naver-like-sdd:wrap` |
| `tasks.md`가 없고 체크된 단계가 없으며 작업 분해 스킬이 있음 | 라우팅 표의 작업 분해 스킬 |
| 미완료 단계가 남음 | 라우팅 표의 구현 스킬. 없으면 넘길 곳 없음 |

- 사용자가 특정 스킬을 지정하면 그 스킬로 넘긴다.
- 해당하는 스펙이 여럿이거나 줄을 정할 수 없으면 후보와 추천을 제시하고 묻는다.
- 넘길 곳이 없으면 이유와 다음에 할 일을 한 줄로 알리고 이 스킬을 끝낸다. 이후 작업은 이 스킬 밖에서 핵심 규칙대로 한다.

## 넘기기
- 고른 곳과 이유를 한 줄로 알린 뒤 그 스킬 하나만 호출한다. 이 플러그인의 스킬에는 요청을 그대로, 작업 분해 스킬에는 스펙 폴더의 `plan.md`·`decisions.md`를 설계 문서로 넘기고 결과를 같은 폴더의 `tasks.md`에 쓰라고 전달한다.
- 넘긴 스킬이 끝나면 다음 단계로 이어 가지 않는다. 다음에 할 일(예: `wrap` 뒤의 브랜치 정리)은 알리기만 한다.
