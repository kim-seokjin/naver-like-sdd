#!/bin/sh
# eval 케이스가 함께 로드하는 Superpowers를 .eval-deps/superpowers에 받는다.
# claude plugin eval은 설치된 다른 플러그인을 불러오지 않으므로 케이스가 이 경로를 직접 가리킨다.
# 버전은 결과를 재현하기 위해 고정한 것이며, 라우팅 규칙은 이 버전에 의존하지 않는다.
set -eu
VERSION=v7.0.2
ROOT=$(cd "$(dirname "$0")/.." && pwd)
DEST="$ROOT/.eval-deps/superpowers"

if [ -f "$DEST/.claude-plugin/plugin.json" ] && [ "$(git -C "$DEST" describe --tags 2>/dev/null)" = "$VERSION" ]; then
  echo "이미 준비됨: $DEST ($VERSION)"
  exit 0
fi
rm -rf "$DEST"
mkdir -p "$ROOT/.eval-deps"
git -c advice.detachedHead=false clone -q --depth 1 --branch "$VERSION" https://github.com/obra/superpowers "$DEST"
echo "준비됨: $DEST ($VERSION)"
