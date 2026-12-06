# 기여하기

## 구조
| 경로 | 내용 |
|---|---|
| `shared/` | 핵심 규칙, 라우팅 표, 문서 템플릿. 스킬과 훅이 이 파일을 읽으므로 규칙은 여기서만 고칩니다 |
| `skills/` | `start`, `spec`, `decide`, `wrap` |
| `hooks/` | 훅 설정과 `sdd_hook.sh` |
| `tests/hook_test.sh` | 훅 시나리오 테스트 |
| `evals/` | `claude plugin eval` 케이스 |

## 개발 중 실행
설치하지 않고 저장소를 바로 불러옵니다.

```bash
claude --plugin-dir /path/to/naver-like-sdd
```

## 훅을 고칠 때
`sdd_hook.sh`는 Python이나 jq 없이 동작해야 하므로 POSIX sh와 기본 도구(`sed`, `awk`, `grep`, `find`, `git` 등)만 씁니다. Windows에서는 Git Bash에서 실행됩니다.

```bash
bash tests/hook_test.sh sh      # jq 필요. sh 대신 dash, bash도 됩니다
```

PR을 열면 CI가 Ubuntu, macOS, Windows에서 같은 테스트를 실행합니다.

## eval
스킬, `shared/`, 훅을 고쳤다면 PR 전에 `claude plugin eval`을 실행하고 결과를 PR에 적어 주세요.

필요한 것: Claude Code 2.1.299 이상, git 2.31 이상. Bash는 OS 샌드박스에서 실행되므로 Windows는 WSL2, Linux는 bubblewrap과 socat이 필요합니다.

```bash
sh evals/setup.sh   # 처음 한 번: Superpowers v7.0.2를 .eval-deps/에 받습니다
claude plugin eval . --ablation none --judge-model sonnet --scaffold --allow-tools Write Edit Bash --no-publish -j 4
```

- `--ablation none`: 플러그인 없는 비교군을 돌리지 않습니다. 케이스는 플러그인이 있을 때의 동작만 확인하므로 비교군은 비용만 두 배로 듭니다.
- `--allow-tools Write Edit Bash`: 케이스가 파일을 고치고 테스트를 실행할 수 있게 합니다.
- `--judge-model sonnet`: 기본 채점 모델(haiku)이 맞는 출력을 실패로 채점한 적이 있습니다.

전체 실행은 약 $8이 들고 5분 정도 걸립니다(2026년 12월 기준). 고친 범위만 돌리려면 `--tag <태그>`나 `--case 이름`을 씁니다.

| 태그 | 확인하는 것 |
|---|---|
| `hook` | 훅이 규칙과 라우팅 표를 주입하고, 스펙 없는 코드 수정에 경고하는지 |
| `routing` | Superpowers와 함께 있을 때 라우팅 표대로 스킬을 고르는지 |
| `start` | `start`가 요청과 스펙 상태에 맞는 스킬로 넘기는지 |

실패하면 `evals/results/<시각>/report.html`에서 실제 출력을 먼저 확인합니다. 출력은 실행마다 달라지므로 `--case 이름 --runs 3`으로 다시 확인합니다. 동작을 일부러 바꿨다면 기대값이 바뀐 케이스를 고치고, 새 동작에는 케이스를 추가합니다. 케이스는 `evals/<케이스>/`의 `case.yaml`(프롬프트와 설정), `fixture.sh`(임시 프로젝트), `graders/*.md`(채점 기준)로 이뤄지며 형식은 [공식 문서](https://code.claude.com/docs/en/plugin-evals)를 참고하세요.

## 릴리스
사용자는 `.claude-plugin/plugin.json`의 `version`이 바뀌어야 업데이트를 받습니다. 사용자에게 내보낼 변경을 main에 합칠 때 `version`을 올립니다. `marketplace.json`에는 버전을 적지 않습니다. 버전을 올린 커밋에 `vX.Y.Z` 태그를 달고 GitHub Release에 변경 요약을 적습니다.
