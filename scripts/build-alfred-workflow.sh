#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_DIR"

WORKFLOW_SRC="$PROJECT_DIR/AlfredWorkflow"
STAGING_DIR="$PROJECT_DIR/build/AlfredWorkflow"
OUTPUT_DIR="$PROJECT_DIR/dist"
BINARY=".build/release/LexicaAlfred"
RULES_SRC="Sources/LexicaCore/Resources/rules.json"

echo "==> Validating workflow source files"
test -f "$WORKFLOW_SRC/info.plist" || { echo "ERROR: Missing info.plist"; exit 1; }

echo "==> Building LexicaAlfred (release)"
swift build -c release --product LexicaAlfred

echo "==> Preparing staging directory"
rm -rf "$STAGING_DIR"
mkdir -p "$STAGING_DIR"

echo "  -> Copying binary"
cp "$BINARY" "$STAGING_DIR/"

echo "  -> Copying rules.json (alongside binary)"
cp "$RULES_SRC" "$STAGING_DIR/"

echo "  -> Copying info.plist"
cp "$WORKFLOW_SRC/info.plist" "$STAGING_DIR/"

if [ -f "$WORKFLOW_SRC/icon.png" ]; then
    echo "  -> Copying icon"
    cp "$WORKFLOW_SRC/icon.png" "$STAGING_DIR/"
fi

echo "  -> Validating staged files"
test -x "$STAGING_DIR/LexicaAlfred" || { echo "ERROR: Binary not staged correctly"; exit 1; }
test -f "$STAGING_DIR/info.plist"   || { echo "ERROR: info.plist not staged"; exit 1; }
test -f "$STAGING_DIR/rules.json"   || { echo "ERROR: rules.json not staged"; exit 1; }

echo "==> Packaging .alfredworkflow"
mkdir -p "$OUTPUT_DIR"
cd "$STAGING_DIR"
zip -r "$OUTPUT_DIR/Lexica.alfredworkflow" . -x "*.DS_Store"
cd "$PROJECT_DIR"

echo "==> Done: $OUTPUT_DIR/Lexica.alfredworkflow"
