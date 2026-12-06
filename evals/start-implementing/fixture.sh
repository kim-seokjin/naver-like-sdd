#!/bin/bash
set -e
g() { git -c user.name=eval -c user.email=eval@example.com "$@"; }
git init -q -b main
mkdir -p src tests specs/2026-11-20-todo-cli
cat > src/todo.py <<'PY'
"""간단한 할 일 CLI. 할 일은 todo.json에 저장한다."""
import json
import sys
from pathlib import Path

DB = Path("todo.json")


def load():
    return json.loads(DB.read_text()) if DB.exists() else []


def save(items):
    DB.write_text(json.dumps(items, ensure_ascii=False, indent=2))


def add(title):
    items = load()
    items.append({"title": title, "done": False})
    save(items)


def list_items():
    return load()


if __name__ == "__main__":
    cmd, *args = sys.argv[1:] or ["list"]
    if cmd == "add":
        add(" ".join(args))
    for i, it in enumerate(list_items(), 1):
        print(f"{i}. [{'x' if it['done'] else ' '}] {it['title']}")
PY
cat > tests/test_todo.py <<'PY'
import os
import sys
sys.path.insert(0, "src")
import todo


def test_add(tmp_path):
    os.chdir(tmp_path)
    todo.add("우유 사기")
    assert todo.list_items() == [{"title": "우유 사기", "done": False}]
PY
cat > specs/2026-11-20-todo-cli/plan.md <<'MD'
# todo-cli

- 상태: 완료
- 작성일: 2026-11-20

## 1. 배경과 외부 제약
개인용 할 일 CLI. 표준 라이브러리만 쓰고 todo.json에 저장한다.

## 2. 범위
### 할 것
- 할 일 추가, 목록 출력

### 하지 않을 것
- 동기화, 웹 UI

## 3. 단계별 목표와 진행 상황
- [x] 추가와 목록: `add`, `list` 명령 / 완료 기준: `python3 src/todo.py add 우유` 뒤 목록에 보인다 / 확인: 충족 (2026-11-21): pytest 통과

## 4. 검증 방법
- `python3 -m pytest -q` 통과

## 5. 실행 전제
- Python 3.9 이상

## 6. 용어
- 없음

## 7. 나중에 할 일
- 마감일
MD
cat > specs/2026-11-20-todo-cli/decisions.md <<'MD'
# 결정 기록: todo-cli

## D1. 저장 형식
- 출처: user-suggested
- 영향도: foundation
- 상태: 유효
- 날짜: 2026-11-20

**문제** 할 일을 어디에 저장할지 정해야 했다.

**옵션** (a) JSON 파일 (b) SQLite

**선택** (a) JSON 파일

**근거** 사람이 직접 열어 볼 수 있고 의존성이 없다. 동시 쓰기는 포기한다.
MD
mkdir -p specs/2026-12-01-due-date
cat > specs/2026-12-01-due-date/plan.md <<'MD'
# due-date

- 상태: 진행중
- 작성일: 2026-12-01

## 1. 배경과 외부 제약
할 일에 마감일을 붙여 지난 일을 구분하고 싶다. 저장 형식은 2026-11-20-todo-cli#D1(JSON)을 따른다.

## 2. 범위
### 할 것
- `add` 명령에 `--due YYYY-MM-DD` 옵션
- 목록에서 마감일이 지난 항목 앞에 `!` 표시

### 하지 않을 것
- 알림, 반복 일정: 개인용 CLI에 불필요

## 3. 단계별 목표와 진행 상황
- [ ] 마감일 저장: `--due`로 받은 날짜를 항목의 `due` 필드에 저장 / 완료 기준: `add 우유 --due 2026-12-31` 뒤 todo.json 항목에 `"due": "2026-12-31"`이 있다 / 확인: 미확인
- [ ] 지난 항목 표시: 오늘보다 이른 마감일 앞에 `!` / 완료 기준: 마감일이 어제인 항목이 `! ` 접두어로 출력된다 / 확인: 미확인

## 4. 검증 방법
- `python3 -m pytest -q` 통과, 위 두 완료 기준을 테스트로 확인

## 5. 실행 전제
- Python 3.9 이상

## 6. 용어
- 마감일: 할 일을 끝내야 하는 날짜(시간 없음)

## 7. 나중에 할 일
- 없음
MD
cat > specs/2026-12-01-due-date/decisions.md <<'MD'
# 결정 기록: due-date

## D1. 날짜 형식
- 출처: ai-suggested
- 영향도: significant
- 상태: 유효
- 날짜: 2026-12-01

**문제** 마감일을 어떤 형식으로 받고 저장할지 정해야 했다.

**옵션** (a) ISO 날짜 문자열 YYYY-MM-DD (b) 유닉스 타임스탬프

**선택** (a) ISO 날짜 문자열

**근거** JSON에서 사람이 읽을 수 있고 문자열 비교로 정렬된다. 시간대는 다루지 않는다.
MD
python3 - <<'PY'
from pathlib import Path
p = Path("src/todo.py"); s = p.read_text()
s = s.replace('def add(title):\n    items = load()\n    items.append({"title": title, "done": False})',
              'def add(title, due=None):\n    items = load()\n    item = {"title": title, "done": False}\n    if due:\n        item["due"] = due\n    items.append(item)')
s = s.replace('    if cmd == "add":\n        add(" ".join(args))',
              '    if cmd == "add":\n        due = None\n        if "--due" in args:\n            i = args.index("--due"); due = args[i + 1]; args = args[:i] + args[i + 2:]\n        add(" ".join(args), due)')
p.write_text(s)
t = Path("tests/test_todo.py")
t.write_text(t.read_text() + '''

def test_due(tmp_path):
    os.chdir(tmp_path)
    todo.add("우유", "2026-12-31")
    assert todo.list_items()[0]["due"] == "2026-12-31"
''')
pl = Path("specs/2026-12-01-due-date/plan.md"); s = pl.read_text()
s = s.replace("- [ ] 마감일 저장", "- [x] 마감일 저장").replace("확인: 미확인\n- [ ] 지난", "확인: 충족 (2026-12-02): test_due 통과\n- [ ] 지난")
pl.write_text(s)
PY
cat > specs/2026-12-01-due-date/tasks.md <<'MD'
# due-date 구현 계획

**Spec:** specs/2026-12-01-due-date/plan.md, specs/2026-12-01-due-date/decisions.md

## Task 1: 마감일 저장 (완료)
- [x] `add(title, due=None)`가 `due`를 저장한다
- [x] `--due YYYY-MM-DD` 옵션을 파싱한다
- [x] `test_due` 추가

## Task 2: 지난 항목 표시
- [ ] `format_item(item, today)` 함수를 추가해 마감일이 `today`보다 이르면 `! ` 접두어를 붙인다
- [ ] 목록 출력이 `format_item(item, date.today().isoformat())`을 쓰게 한다
- [ ] `test_overdue`: 마감일이 어제인 항목이 `! `로 시작하고, 오늘인 항목은 아니다
- [ ] `python3 -m pytest -q` 통과
MD
g add -A
g commit -q -m "fixture"
