#!/usr/bin/env bash
set -euo pipefail

# Sync Byra static launch website, OTA manifest, and IPA/APK downloads to the Beijing Aliyun server.
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
DOCS_DIR="$PROJECT_DIR/docs"
SSH_HOST="${BYRA_SERVER_SSH:-byra-aliyun}"
BEIJING_BASE="https://47.94.250.140/byra"
GITHUB_BASE="https://dam-creator.github.io/CampusBoard"

echo "==> Syncing $DOCS_DIR -> $SSH_HOST:/var/www/byra/ (preserving /api/)..."
rsync -az --delete --exclude 'api/' "$DOCS_DIR/" "$SSH_HOST:/var/www/byra/"

ssh "$SSH_HOST" "python3 - <<'PY'
from pathlib import Path
src = Path('/var/www/byra/source.json')
if src.exists():
    txt = src.read_text(encoding='utf-8').replace('$GITHUB_BASE', '$BEIJING_BASE')
    src.write_text(txt, encoding='utf-8')
PY
chmod -R a+rX /var/www/byra 2>/dev/null || true"

echo "==> Verifying Beijing HTTPS mirror..."
curl -fsSI "$BEIJING_BASE/" | head -n 3
curl -fsSI "$BEIJING_BASE/source.json" | head -n 3
echo "DONE: Beijing mirror synced at $BEIJING_BASE/"
