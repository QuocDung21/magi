#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT="$ROOT_DIR/Magi.xcodeproj"
DERIVED_DATA="${DERIVED_DATA:-/tmp/MagiDerivedData}"
MODE="${1:-dev}"

case "$MODE" in
  dev|debug)
    echo ">>> Building Magi [DEV / Debug] (com.sasuke.Magi.dev)..."
    xcodebuild build \
      -project "$PROJECT" \
      -scheme "Magi Dev" \
      -configuration Debug \
      -destination "platform=macOS" \
      -derivedDataPath "$DERIVED_DATA"
    echo ">>> Output: $DERIVED_DATA/Build/Products/Debug/Magi Dev.app"
    ;;
  rl|release)
    echo ">>> Building Magi [RELEASE] (com.sasuke.Magi)..."
    xcodebuild build \
      -project "$PROJECT" \
      -scheme "Magi Release" \
      -configuration Release \
      -destination "platform=macOS" \
      -derivedDataPath "$DERIVED_DATA"
    echo ">>> Output: $DERIVED_DATA/Build/Products/Release/Magi.app"
    ;;
  test)
    echo ">>> Running Magi unit tests [DEV / Debug]..."
    xcodebuild test \
      -project "$PROJECT" \
      -scheme "Magi Dev" \
      -configuration Debug \
      -destination "platform=macOS" \
      -derivedDataPath "$DERIVED_DATA"
    ;;
  *)
    echo "Usage: $0 {dev|rl|release|test}"
    exit 1
    ;;
esac
