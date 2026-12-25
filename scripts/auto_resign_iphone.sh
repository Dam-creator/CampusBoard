#!/usr/bin/env bash
set -euo pipefail

# CampusBoard Automatic 7-Day Re-Sign Helper for Personal Mac + iPhone
# Checks provisioning profile expiry for dev.johndan.campusboard; when <= MIN_HOURS_LEFT
# (default 48h) and the paired iPhone is reachable (USB or same Wi-Fi), silently
# rebuilds, renews the 7-day Personal Team profile, and installs over the existing app
# without losing any local tasks, followed channels, or Keychain credentials.

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
if [[ -d "$SCRIPT_DIR/BuildMirror/CampusBoard.xcodeproj" ]]; then
  PROJECT_DIR="$SCRIPT_DIR/BuildMirror"
else
  PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
fi
PROJECT="$PROJECT_DIR/CampusBoard.xcodeproj"
BUNDLE_ID="dev.johndan.campusboard"
DEVICE_ID="${CAMPUSBOARD_DEVICE_ID:-}"
if [[ -z "$DEVICE_ID" && -f "$SCRIPT_DIR/.device-id" ]]; then
  DEVICE_ID="$(tr -d '[:space:]' < "$SCRIPT_DIR/.device-id")"
elif [[ -z "$DEVICE_ID" && -f "$PROJECT_DIR/.local-device-id" ]]; then
  DEVICE_ID="$(tr -d '[:space:]' < "$PROJECT_DIR/.local-device-id")"
fi
if [[ -z "$DEVICE_ID" ]]; then
  # Auto-discover the first paired physical iPhone if no explicit UDID is configured
  DEVICE_ID="$(xcrun devicectl list devices --json-output /tmp/cb_autodetect.json >/dev/null 2>&1 && python3 -c '
import json
d = json.load(open("/tmp/cb_autodetect.json"))
for dev in d.get("result", {}).get("devices", []):
    hp = dev.get("hardwareProperties", {})
    if hp.get("reality") == "physical" and hp.get("platform") == "iOS":
        print(hp.get("udid") or dev.get("identifier") or "")
        break
' 2>/dev/null; rm -f /tmp/cb_autodetect.json)"
fi
MIN_HOURS_LEFT="${CAMPUSBOARD_MIN_HOURS_LEFT:-48}"
LOG_DIR="$HOME/Library/Logs/CampusBoard"
LOG_FILE="$LOG_DIR/auto-resign.log"
mkdir -p "$LOG_DIR"

MODE="auto"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --check) MODE="check"; shift ;;
    --force) MODE="force"; shift ;;
    -h|--help)
      echo "Usage: $0 [--check | --force]"
      exit 0
      ;;
    *) echo "Unknown flag: $1" >&2; exit 1 ;;
  esac
done

log() {
  local line="[$(date '+%Y-%m-%d %H:%M:%S')] $*"
  echo "$line"
  echo "$line" >> "$LOG_FILE"
}

notify() {
  local title="$1" msg="$2"
  osascript -e "display notification \"${msg//\"/\\\"}\" with title \"${title//\"/\\\"}\"" >/dev/null 2>&1 || true
}

# Inspect latest provisioning profile expiration for this bundle ID
profile_hours_left() {
  python3 - "$BUNDLE_ID" << 'PY'
import glob, os, plistlib, subprocess, sys, datetime
bid = sys.argv[1]
roots = [
    os.path.expanduser("~/Library/Developer/Xcode/UserData/Provisioning Profiles/*.mobileprovision"),
    os.path.expanduser("~/Library/MobileDevice/Provisioning Profiles/*.mobileprovision"),
]
best_exp = None
for pat in roots:
    for path in glob.glob(pat):
        try:
            xml = subprocess.check_output(["security", "cms", "-D", "-i", path], stderr=subprocess.DEVNULL)
            pl = plistlib.loads(xml)
            app_id = pl.get("Entitlements", {}).get("application-identifier", "")
            if app_id.endswith("." + bid):
                exp = pl.get("ExpirationDate")
                if exp and (best_exp is None or exp > best_exp):
                    best_exp = exp
        except Exception:
            pass
if best_exp is None:
    print("NONE")
else:
    if best_exp.tzinfo is None:
        best_exp = best_exp.replace(tzinfo=datetime.timezone.utc)
    now = datetime.datetime.now(datetime.timezone.utc)
    hrs = (best_exp - now).total_seconds() / 3600.0
    print(f"{hrs:.1f}|{best_exp.astimezone().strftime('%Y-%m-%d %H:%M')}")
PY
}

STATUS="$(profile_hours_left)"
if [[ "$STATUS" == "NONE" ]]; then
  HOURS_LEFT="-1"
  EXP_HUMAN="未找到"
else
  HOURS_LEFT="${STATUS%%|*}"
  EXP_HUMAN="${STATUS#*|}"
fi

# Check whether target iPhone is currently reachable (USB or paired Wi-Fi)
# Avoid `cmd | grep -q` under pipefail (SIGPIPE false negative) by inspecting JSON output.
device_state() {
  local tmp_json
  tmp_json="$(mktemp /tmp/campusboard_devctl.XXXXXX.json)"
  if ! xcrun devicectl list devices --json-output "$tmp_json" >/dev/null 2>&1; then
    rm -f "$tmp_json"
    echo "no|none"
    return
  fi
  python3 - "$tmp_json" "$DEVICE_ID" << 'PY'
import json, sys
path, target = sys.argv[1], sys.argv[2]
try:
    d = json.load(open(path, encoding="utf-8"))
except Exception:
    print("no|none"); sys.exit(0)
for dev in d.get("result", {}).get("devices", []):
    hp = dev.get("hardwareProperties", {})
    cp = dev.get("connectionProperties", {})
    ids = {hp.get("udid"), dev.get("identifier")}
    if target in ids:
        state = cp.get("tunnelState") or ""
        transport = cp.get("transportType") or "unknown"
        if state in ("connected", "available") or cp.get("pairingState") == "paired" and transport in ("wired", "localNetwork"):
            print(f"yes|{transport} ({state or 'paired'})")
            sys.exit(0)
print("no|offline")
PY
  rm -f "$tmp_json"
}

DEV_INFO="$(device_state)"
REACHABLE="${DEV_INFO%%|*}"
TRANSPORT="${DEV_INFO#*|}"

if [[ "$MODE" == "check" ]]; then
  echo "Bundle ID   : $BUNDLE_ID"
  echo "Profile Exp : $EXP_HUMAN (剩余约 ${HOURS_LEFT} 小时)"
  echo "Renew Window: <= ${MIN_HOURS_LEFT} 小时触发自动续签"
  echo "iPhone Reach: $REACHABLE ($TRANSPORT)"
  exit 0
fi

NEEDS_RENEW="$(python3 -c "print('yes' if float('$HOURS_LEFT') <= float('$MIN_HOURS_LEFT') else 'no')")"
if [[ "$MODE" != "force" && "$NEEDS_RENEW" != "yes" ]]; then
  log "SKIP: Profile valid until $EXP_HUMAN (${HOURS_LEFT}h left > ${MIN_HOURS_LEFT}h threshold)."
  exit 0
fi

if [[ "$REACHABLE" != "yes" ]]; then
  log "DEFER: Profile needs renewal (${HOURS_LEFT}h left), but iPhone is unreachable right now."
  URGENT="$(python3 -c "print('yes' if float('$HOURS_LEFT') <= 24 else 'no')")"
  if [[ "$URGENT" == "yes" ]]; then
    notify "校园信息台签名即将到期" "剩余约 ${HOURS_LEFT} 小时（${EXP_HUMAN} 到期），请将 iPhone 与 Mac 连入同一 Wi-Fi 或插线自动续签。"
  fi
  exit 0
fi

log "RENEW: Starting Release re-sign & install (reason=$MODE, hours_left=$HOURS_LEFT)..."
BUILD_DIR="$(mktemp -d /tmp/campusboard_resign.XXXXXX)"
BACKUP_PROFILES="$BUILD_DIR/old_profiles"
mkdir -p "$BACKUP_PROFILES"

restore_profiles_on_error() {
  if ls "$BACKUP_PROFILES"/*.mobileprovision >/dev/null 2>&1; then
    mkdir -p "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
    cp -f "$BACKUP_PROFILES"/*.mobileprovision "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles/" 2>/dev/null || true
  fi
}
trap 'rm -rf "$BUILD_DIR"' EXIT

# Move expiring profile aside so Xcode -allowProvisioningUpdates mints a fresh 7-day profile from Apple
python3 - "$BUNDLE_ID" "$BACKUP_PROFILES" << 'PY'
import glob, os, plistlib, shutil, subprocess, sys
bid, backup = sys.argv[1], sys.argv[2]
for pat in [
    os.path.expanduser("~/Library/Developer/Xcode/UserData/Provisioning Profiles/*.mobileprovision"),
    os.path.expanduser("~/Library/MobileDevice/Provisioning Profiles/*.mobileprovision"),
]:
    for path in glob.glob(pat):
        try:
            xml = subprocess.check_output(["security", "cms", "-D", "-i", path], stderr=subprocess.DEVNULL)
            pl = plistlib.loads(xml)
            if pl.get("Entitlements", {}).get("application-identifier", "").endswith("." + bid):
                shutil.move(path, os.path.join(backup, os.path.basename(path)))
        except Exception:
            pass
PY

if ! xcodebuild \
  -project "$PROJECT" \
  -scheme CampusBoard \
  -configuration Release \
  -destination "platform=iOS,id=$DEVICE_ID" \
  -derivedDataPath "$BUILD_DIR" \
  -allowProvisioningUpdates \
  build >"$BUILD_DIR/build.log" 2>&1; then
  restore_profiles_on_error
  log "ERROR: xcodebuild failed (see last lines):"
  tail -n 20 "$BUILD_DIR/build.log" >> "$LOG_FILE"
  notify "校园信息台自动续签失败" "请检查 Mac 网络或 Xcode Apple 账号登录状态。"
  exit 1
fi

APP_PATH="$BUILD_DIR/Build/Products/Release-iphoneos/CampusBoard.app"
if ! xcrun devicectl device install app --device "$DEVICE_ID" "$APP_PATH" >>"$LOG_FILE" 2>&1; then
  log "ERROR: devicectl install failed."
  notify "校园信息台自动续签安装失败" "请解锁 iPhone 并保持与 Mac 连接后重试。"
  exit 1
fi

NEW_STATUS="$(profile_hours_left)"
NEW_EXP="${NEW_STATUS#*|}"
log "SUCCESS: Re-signed and installed on iPhone. New expiry: $NEW_EXP"
notify "校园信息台已自动续签 7 天" "已更新到最新构建，新有效期至 ${NEW_EXP}。"
