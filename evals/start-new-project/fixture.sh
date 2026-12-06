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
rm -rf specs
g add -A
g commit -q -m "fixture"
