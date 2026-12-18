#!/bin/bash
# 배경화면 필터 — 1단계 기술 검증 프로토타입 실행 스크립트 (macOS)
#
# 사용법:
#   bash run.sh
#   (또는 ./run.sh — 실행 권한이 있을 때)
#
# 하는 일: Stage1Prototype.swift를 swiftc로 한 번 컴파일해 /tmp/wf-stage1에 만든 뒤 바로 실행한다.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

if ! command -v swiftc >/dev/null 2>&1; then
  echo "swiftc를 찾을 수 없습니다. Xcode Command Line Tools를 먼저 설치하세요: xcode-select --install" >&2
  exit 1
fi

if [ ! -f Stage1Prototype.swift ]; then
  echo "Stage1Prototype.swift가 이 폴더($SCRIPT_DIR)에 없습니다." >&2
  exit 1
fi

swiftc -O -framework Cocoa -framework QuartzCore Stage1Prototype.swift -o /tmp/wf-stage1 && /tmp/wf-stage1
