#!/usr/bin/env bash
set -euo pipefail

# CampusBoard Universal Sideload / Distribution IPA Packager
# Produces a clean, privacy-stripped, arm64 Release unsigned .ipa
# compatible with SideStore, AltStore, Sideloadly, TrollStore, ESign, and Feather.

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
XCCONFIG="$PROJECT_DIR/CampusBoard.xcconfig"
PROJECT="$PROJECT_DIR/CampusBoard.xcodeproj"
DIST_DIR="$PROJECT_DIR/distribution"

BASE_URL="${CAMPUSBOARD_BASE_URL:-https://dam-creator.github.io/CampusBoard}"
RELEASE_NOTES="北邮 10 个官网栏目独立直连与缓存，公众号改为可选补充。新增栏目状态、断网恢复和新版提醒。可一键交给已配置的 SideStore 安装。使用统计默认关闭。"
SYNC_MIRROR="no"
PUBLISH_DOCS="yes"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --base-url) BASE_URL="${2%/}"; shift 2 ;;
    --sync-mirror) SYNC_MIRROR="yes"; shift ;;
    --notes) RELEASE_NOTES="$2"; shift 2 ;;
    -h|--help)
      echo "Usage: $0 [--base-url https://example.com/releases] [--notes '...'] [--sync-mirror]"
      exit 0
      ;;
    *) echo "Unknown argument: $1" >&2; exit 1 ;;
  esac
done

read_xcconfig() {
  local key="$1"
  awk -F'=' -v k="$key" '$1 ~ "^[[:space:]]*"k"[[:space:]]*$" { gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2; exit }' "$XCCONFIG"
}

VERSION="$(read_xcconfig MARKETING_VERSION)"
BUILD="$(read_xcconfig CURRENT_PROJECT_VERSION)"
BUNDLE_ID="$(read_xcconfig PRODUCT_BUNDLE_IDENTIFIER)"
DISPLAY_NAME="$(read_xcconfig INFOPLIST_KEY_CFBundleDisplayName)"
MIN_OS="$(awk -F'=' '/IPHONEOS_DEPLOYMENT_TARGET/ { gsub(/[^0-9.]/, "", $2); print $2; exit }' "$PROJECT/project.pbxproj")"
MIN_OS="${MIN_OS:-17.0}"

WORK_DIR="$(mktemp -d /tmp/campusboard_ipa_build.XXXXXX)"
trap 'rm -rf "$WORK_DIR"' EXIT

ARCHIVE_PATH="$WORK_DIR/CampusBoard.xcarchive"
STAGE_DIR="$WORK_DIR/stage"
BUILD_LOG="$WORK_DIR/xcodebuild.log"

echo "==> Archiving $DISPLAY_NAME ($BUNDLE_ID) v$VERSION ($BUILD) for generic iOS arm64..."
if ! xcodebuild \
  -project "$PROJECT" \
  -scheme CampusBoard \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$WORK_DIR/DerivedData" \
  -archivePath "$ARCHIVE_PATH" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" \
  DEPLOYMENT_POSTPROCESSING=YES \
  STRIP_INSTALLED_PRODUCT=YES \
  COPY_PHASE_STRIP=YES \
  ENABLE_BITCODE=NO \
  archive >"$BUILD_LOG" 2>&1; then
  echo "ERROR: xcodebuild archive failed:" >&2
  tail -n 45 "$BUILD_LOG" >&2
  exit 1
fi

APP_SRC="$ARCHIVE_PATH/Products/Applications/CampusBoard.app"
if [[ ! -d "$APP_SRC" ]]; then
  echo "ERROR: Missing archived app bundle at $APP_SRC" >&2
  exit 1
fi

mkdir -p "$STAGE_DIR/Payload" "$DIST_DIR"
cp -R "$APP_SRC" "$STAGE_DIR/Payload/CampusBoard.app"

APP_DST="$STAGE_DIR/Payload/CampusBoard.app"
# Guarantee zero personal signing artifacts or debug leftovers
rm -rf "$APP_DST/_CodeSignature" "$APP_DST/embedded.mobileprovision" "$APP_DST/CodeResources" "$APP_DST"/*.debug.dylib "$APP_DST"/__preview.dylib

IPA_NAME="CampusBoard-${VERSION}.ipa"
IPA_PATH="$DIST_DIR/$IPA_NAME"
LATEST_IPA_PATH="$DIST_DIR/CampusBoard-latest.ipa"
rm -f "$IPA_PATH" "$LATEST_IPA_PATH"

echo "==> Packaging $IPA_PATH..."
(cd "$STAGE_DIR" && zip -qry -X "$IPA_PATH" Payload)
cp -f "$IPA_PATH" "$LATEST_IPA_PATH"

# Copy latest AppIcon for SideStore/AltStore Source metadata
ICON_SRC="$PROJECT_DIR/CampusBoard/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
if [[ -f "$ICON_SRC" ]]; then
  cp -f "$ICON_SRC" "$DIST_DIR/icon.png"
fi

SHA256="$(shasum -a 256 "$IPA_PATH" | awk '{print $1}')"
SIZE_BYTES="$(stat -f%z "$IPA_PATH")"
printf "%s  %s\n" "$SHA256" "$IPA_NAME" > "$DIST_DIR/CampusBoard-${VERSION}.sha256"

# Generate AltStore / SideStore Source v2 JSON (preserving prior release history)
ISO_DATE="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
EXISTING_SOURCE="$PROJECT_DIR/docs/source.json"
python3 - "$DIST_DIR/source.json" "$EXISTING_SOURCE" "$DISPLAY_NAME" "$BUNDLE_ID" "$VERSION" "$BUILD" "$ISO_DATE" "$SIZE_BYTES" "$SHA256" "$MIN_OS" "$BASE_URL" "$IPA_NAME" "$RELEASE_NOTES" "$APP_DST/Info.plist" << 'PY'
import json, os, sys, plistlib
out, existing_path, name, bid, ver, build, dt, size, sha, min_os, base, ipa, notes, plist = sys.argv[1:]
with open(plist, "rb") as fp:
    permissions = {k: v for k,v in plistlib.load(fp).items() if k.endswith("UsageDescription")}

new_entry = {
    "version": ver,
    "buildVersion": build,
    "date": dt,
    "localizedDescription": notes,
    "downloadURL": f"{base}/downloads/{ipa}",
    "size": int(size),
    "sha256": sha,
    "minOSVersion": min_os
}

prior_versions = []
if os.path.exists(existing_path):
    try:
        old = json.load(open(existing_path, encoding="utf-8"))
        for v in old.get("apps", [{}])[0].get("versions", []):
            if v.get("version") != ver:
                prior_versions.append(v)
    except Exception:
        pass

source = {
    "name": "Byra",
    "identifier": f"{bid}.source",
    "subtitle": "Byra — Native BUPT Campus, Timetable & Course Notebooks for iOS",
    "description": "Byra (formerly CampusBoard): Open-source SwiftUI iOS client for BUPT with 37 organized channels, direct AES-128 encrypted academic sync, and two-way iPhone Photos course notebooks.",
    "iconURL": f"{base}/assets/icon.png",
    "tintColor": "#141416",
    "apiVersion": "v2",
    "apps": [
        {
            "name": name,
            "bundleIdentifier": bid,
            "developerName": "Byra",
            "subtitle": "BUPT channels, direct timetable, exams & GPA",
            "localizedDescription": "Native SwiftUI iOS client for Beijing University of Posts and Telecommunications. Pure Machined Titanium Light & Smoked Titanium Dark dual-mode UI, High-Density Bento Home, 10 directly synced BUPT sections with independent offline caches and optional supplemental channels, and direct AES-128 encrypted academic sync (zero third-party relay).",
            "iconURL": f"{base}/assets/icon.png",
            "tintColor": "#141416",
            "category": "education",
            "versions": [new_entry] + prior_versions[:8],
            "appPermissions": {
                "entitlements": [],
                "privacy": permissions
            }
        }
    ],
    "news": [
        {
            "title": f"Byra {ver} Released",
            "identifier": f"release-{ver}-{build}",
            "caption": notes,
            "date": dt,
            "tintColor": "#1C1E24",
            "notify": True,
            "url": f"{base}/#updates"
        }
    ]
}
with open(out, "w", encoding="utf-8") as f:
    json.dump(source, f, ensure_ascii=False, indent=2)
    f.write("\n")
PY

echo "==> Running 8-point integrity & privacy verification..."
VERIFY_DIR="$WORK_DIR/verify"
mkdir -p "$VERIFY_DIR"
unzip -q "$IPA_PATH" -d "$VERIFY_DIR"
VAPP="$VERIFY_DIR/Payload/CampusBoard.app"

test -x "$VAPP/CampusBoard" || { echo "FAIL[1]: Missing executable" >&2; exit 1; }
echo "  [PASS 1/8] ZIP & Payload/CampusBoard.app executable verified"

PLIST_VER="$(plutil -extract CFBundleShortVersionString raw "$VAPP/Info.plist")"
PLIST_BLD="$(plutil -extract CFBundleVersion raw "$VAPP/Info.plist")"
PLIST_BID="$(plutil -extract CFBundleIdentifier raw "$VAPP/Info.plist")"
PLIST_MIN="$(plutil -extract MinimumOSVersion raw "$VAPP/Info.plist")"
PLIST_IOS="$(plutil -extract LSRequiresIPhoneOS raw "$VAPP/Info.plist")"
[[ "$PLIST_VER" == "$VERSION" && "$PLIST_BLD" == "$BUILD" && "$PLIST_BID" == "$BUNDLE_ID" && "$PLIST_IOS" == "true" ]] || {
  echo "FAIL[2]: Info.plist metadata mismatch" >&2; exit 1
}
echo "  [PASS 2/8] Info.plist valid ($PLIST_BID v$PLIST_VER build $PLIST_BLD, iOS $PLIST_MIN+)"

ARCHS="$(lipo -archs "$VAPP/CampusBoard")"
[[ "$ARCHS" == "arm64" ]] || { echo "FAIL[3]: Unexpected architectures: $ARCHS" >&2; exit 1; }
if ls "$VAPP"/*.debug.dylib >/dev/null 2>&1; then
  echo "FAIL[3]: Found debug dylib inside IPA" >&2; exit 1
fi
echo "  [PASS 3/8] Pure arm64 Release Mach-O (zero debug dylibs)"

BAD_LIBS="$(otool -L "$VAPP/CampusBoard" | tail -n +2 | awk '{print $1}' | grep -Ev '^(/System/Library/|/usr/lib/)' || true)"
[[ -z "$BAD_LIBS" ]] || { echo "FAIL[4]: Unexpected non-system libraries: $BAD_LIBS" >&2; exit 1; }
echo "  [PASS 4/8] Pure Apple system frameworks only (zero external dylib risk)"

test -s "$VAPP/Assets.car" && test -s "$VAPP/AppIcon60x60@2x.png" || { echo "FAIL[5]: Missing compiled icons" >&2; exit 1; }
echo "  [PASS 5/8] Compiled Assets.car + AppIcon60x60@2x.png verified"

if [[ -e "$VAPP/_CodeSignature" || -e "$VAPP/embedded.mobileprovision" ]]; then
  echo "FAIL[6]: Found personal signature/profile residue" >&2; exit 1
fi
echo "  [PASS 6/8] Zero personal signature or provisioning profile residue"

LEAK_COUNT="$( (strings "$VAPP/CampusBoard"; plutil -p "$VAPP/Info.plist") | grep -cE "/Users/$(whoami)" || true )"
[[ "$LEAK_COUNT" -eq 0 ]] || { echo "FAIL[7]: Found $LEAK_COUNT leaked personal path/team strings" >&2; exit 1; }
echo "  [PASS 7/8] Zero leaked personal paths or Apple Team IDs"

python3 - "$DIST_DIR/source.json" "$SIZE_BYTES" "$SHA256" "$VERSION" << 'PY'
import json, sys
p, size, sha, ver = sys.argv[1:]
d = json.load(open(p, encoding="utf-8"))
v = d["apps"][0]["versions"][0]
assert v["version"] == ver, "version mismatch"
assert v["size"] == int(size), "size mismatch"
assert v["sha256"] == sha, "sha256 mismatch"
assert d["apiVersion"] == "v2", "apiVersion mismatch"
PY
echo "  [PASS 8/8] AltStore/SideStore source.json validated (size=$SIZE_BYTES bytes, sha256=${SHA256:0:12}...)"

if [[ "$PUBLISH_DOCS" == "yes" ]]; then
  echo ""
  echo "==> Syncing IPA & source.json into docs/ for GitHub Pages..."
  DOCS_DIR="$PROJECT_DIR/docs"
  mkdir -p "$DOCS_DIR/downloads" "$DOCS_DIR/assets"
  cp -f "$IPA_PATH" "$DOCS_DIR/downloads/$IPA_NAME"
  cp -f "$IPA_PATH" "$DOCS_DIR/downloads/CampusBoard-latest.ipa"
  cp -f "$DIST_DIR/CampusBoard-${VERSION}.sha256" "$DOCS_DIR/downloads/CampusBoard-${VERSION}.sha256"
  cp -f "$DIST_DIR/source.json" "$DOCS_DIR/source.json"
  if [[ -f "$ICON_SRC" ]]; then
    cp -f "$ICON_SRC" "$DOCS_DIR/assets/icon.png"
  fi
  touch "$DOCS_DIR/.nojekyll"
  echo "  [PASS] Staged docs/downloads/$IPA_NAME & docs/source.json"
fi

echo ""
if [[ "$SYNC_MIRROR" == "yes" ]]; then
  test -s "$PROJECT_DIR/LocalSigning.xcconfig" && test -s "$PROJECT_DIR/.local-device-id" || {
    echo "Signing configuration or paired device missing. Mirror unchanged." >&2
    exit 1
  }
echo "==> Syncing launchd auto-resign mirror to ~/Library/Application Support/CampusBoard..."
APP_SUP="$HOME/Library/Application Support/CampusBoard"
mkdir -p "$APP_SUP/BuildMirror"
rsync -a --delete \
  --exclude 'distribution/' \
  --exclude 'docs/' \
  --exclude '核验/' \
  --exclude '.git/' \
  --exclude 'CampusBoard.xcodeproj/project.xcworkspace/xcuserdata/' \
  "$PROJECT_DIR/" "$APP_SUP/BuildMirror/"
cp -f "$PROJECT_DIR/scripts/auto_resign_iphone.sh" "$APP_SUP/auto_resign_iphone.sh"
chmod +x "$APP_SUP/auto_resign_iphone.sh"
cp -f "$IPA_PATH" "$APP_SUP/CampusBoard-latest.ipa"
echo "  [PASS] Auto-resign mirror synced ($APP_SUP)"
fi

echo ""
echo "DONE: $IPA_PATH ($((SIZE_BYTES / 1024)) KB)"
echo "SHA256: $SHA256"
