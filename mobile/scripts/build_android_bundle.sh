#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 2 || $# -gt 3 || ! "$2" =~ ^[1-9][0-9]*$ ]]; then
  echo "Usage: $0 <build-name> <positive-build-number> [dart-define-file]" >&2
  exit 64
fi
BUILD_NAME="$1"
BUILD_NUMBER="$2"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MOBILE_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
DEFINE_FILE="${3:-$MOBILE_DIR/.env.android.prod.json}"
if [[ ! -f "$DEFINE_FILE" || ! -f "$MOBILE_DIR/android/key.properties" ]]; then
  echo "Android release requires a define file and android/key.properties." >&2
  exit 66
fi
# 호출한 작업 디렉터리에 상대적인 설정 경로도 유지해요.
DEFINE_FILE="$(cd "$(dirname "$DEFINE_FILE")" && pwd)/$(basename "$DEFINE_FILE")"
cd "$MOBILE_DIR"
flutter build appbundle --release \
  --build-name="$BUILD_NAME" \
  --build-number="$BUILD_NUMBER" \
  --dart-define-from-file="$DEFINE_FILE"
