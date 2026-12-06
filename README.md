# naver-like-sdd

AI와 일할 때 사라지기 쉬운 의도, 결정의 맥락, 시행착오를 코드 옆의 두 문서에 남기는 Claude Code 플러그인입니다.

> NAVER D2 [우리 팀만의 스펙 주도 개발 정착기](https://youtu.be/6R1V_PFJdUw)(NAVER Engineering Day 10th, 네이버 파이낸셜 AI 데이터랩 류성균) 발표에서 영감을 받았습니다. 원칙을 참고해 새로 만든 **비공식** 플러그인이며 네이버와 관련이 없습니다.

## 설치
필요한 것: `git`. Windows에서는 [Git for Windows](https://git-scm.com/downloads/win)의 Git Bash가 필요합니다.

Claude Code 세션에서 실행합니다(2.1.275 이상).

```
/plugin install naver-like-sdd --marketplace kim-seokjin/naver-like-sdd
```

이전 버전에서는 `/plugin marketplace add kim-seokjin/naver-like-sdd` 뒤에 `/plugin install naver-like-sdd@naver-like-sdd`를 실행합니다.

업데이트는 자동으로 받지 않습니다. `/plugin`의 Marketplaces 탭에서 자동 업데이트를 켜거나 터미널에서 `claude plugin update naver-like-sdd@naver-like-sdd`를 실행합니다.

## 사용
| 명령 | 하는 일 |
|---|---|
| `/naver-like-sdd:start [요청]` | 요청과 스펙 상태를 보고 아래 스킬이나 다른 설치된 스킬로 넘김 |
| `/naver-like-sdd:spec [설명 또는 문서 경로]` | 질문으로 구체화해 두 문서 작성, 기존 문서 변환 |
| `/naver-like-sdd:decide [내용]` | 결정 추가, 확정, 번복, 재논의 표시 |
| `/naver-like-sdd:wrap [스펙 폴더]` | 완료 기준과 코드 대조, 빠진 결정 기록 |

```
specs/2026-11-24-작업명/
├── plan.md        # 무엇을: 의도, 범위, 목표, 완료 기준
└── decisions.md   # 왜: 문제, 옵션, 선택, 근거
```

결정의 라벨과 규칙은 [shared/core-rules.md](shared/core-rules.md)에 있습니다.

어느 명령을 쓸지 모르면 `/naver-like-sdd:start`로 시작하세요.

## 다른 스킬과 함께 쓰기
[Superpowers](https://github.com/obra/superpowers)처럼 역할이 겹치는 스킬이 함께 설치되어 있으면 [shared/routing.md](shared/routing.md)의 라우팅 표를 따릅니다. 설계는 `spec`이 맡고 `superpowers:brainstorming`은 쓰지 않으며, 작업 분해와 구현은 원래 스킬을 쓰되 작업 분해 결과는 스펙 폴더의 `tasks.md`에 남깁니다. 마무리할 때는 `wrap`을 먼저 실행합니다.

## 훅
`specs/*/decisions.md`가 있는 프로젝트에서만 동작하므로, 새 프로젝트에서는 첫 스펙을 만든 뒤 시작하는 세션부터 규칙이 전달됩니다. 진행 중인 스펙은 `plan.md`의 `- 상태: 진행중` 줄로 판단합니다.

- **SessionStart:** 핵심 규칙, 라우팅 표, 진행 중인 스펙 목록을 Claude에게 전달합니다.
- **SubagentStart:** 진행 중인 스펙이 있으면 서브에이전트에도 규칙을 전달하고, 결정을 메인 세션에 보고하게 합니다.
- **PreToolUse:** 진행 중인 스펙 없이 Write, Edit, NotebookEdit로 코드 파일을 고치려 하면 미리 경고합니다.
- **Stop:** 응답이 끝날 때 코드 파일의 변화를 비교해, 셸 명령 등으로 고친 코드도 사후에 경고합니다. git 저장소에서만 동작합니다.

PreToolUse와 Stop의 경고는 합쳐서 세션당 한 번이며 작업을 막지 않습니다.

한계:
- 진행 중인 스펙이 하나라도 있으면 그 스펙과 무관한 코드를 고쳐도 경고하지 않습니다.
- Stop은 세션 중에 사람이 직접 고친 코드나 `git pull`, 브랜치 전환으로 바뀐 코드도 구분하지 않고 알립니다.

## 기여하기
[CONTRIBUTING.md](CONTRIBUTING.md)를 참고하세요.

## 라이선스
[MIT](LICENSE)
