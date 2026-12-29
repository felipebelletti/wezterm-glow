#!/usr/bin/env bash
#
# Auto-updater for WezTermGlow (macOS arm64).
# Checks GitHub Releases on felipebelletti/wezterm-glow, verifies SHA-256,
# re-signs locally, and atomically swaps the target .app bundle without
# killing a running WezTerm process.
#
# Optional config file: ~/.config/wezterm/glow-updater.env
#   REPO="felipebelletti/wezterm-glow"
#   TARGET_APP="/Applications/WezTermGlow.app"   # or "/Applications/WezTerm.app" when ready to switch
#   NOTIFY="1"
#
# Usage:
#   update-wezterm-glow.sh           # update if a newer release is available
#   update-wezterm-glow.sh --check   # check only, do not install
#   update-wezterm-glow.sh --force   # reinstall latest release even if tag matches

set -euo pipefail

export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

REPO="felipebelletti/wezterm-glow"
TARGET_APP="/Applications/WezTermGlow.app"
NOTIFY="1"

CONF_FILE="$HOME/.config/wezterm/glow-updater.env"
if [ -f "$CONF_FILE" ]; then
  # shellcheck disable=SC1090
  . "$CONF_FILE"
fi

STATE_DIR="$HOME/.local/state/wezterm-glow"
STATE_FILE="$STATE_DIR/installed-tag"
mkdir -p "$STATE_DIR"

MODE="update"
case "${1:-}" in
  --check) MODE="check" ;;
  --force) MODE="force" ;;
  "")      MODE="update" ;;
  *)
    echo "Usage: $0 [--check|--force]" >&2
    exit 2
    ;;
esac

log() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"
}

notify_user() {
  [ "$NOTIFY" = "1" ] || return 0
  local title="$1"
  local msg="$2"
  osascript -e "display notification \"${msg//\"/\\\"}\" with title \"${title//\"/\\\"}\"" >/dev/null 2>&1 || true
}

# Fetch latest release metadata via GitHub REST API (public repo — no token required)
RELEASE_JSON=$(curl -fsSL --connect-timeout 15 --max-time 30 \
  -H "Accept: application/vnd.github+json" \
  "https://api.github.com/repos/${REPO}/releases/latest")

TAG=$(printf '%s' "$RELEASE_JSON" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("tag_name",""))')
ZIP_URL=$(printf '%s' "$RELEASE_JSON" | python3 -c '
import json, sys
for a in json.load(sys.stdin).get("assets", []):
    if a.get("name") == "WezTermGlow-macos-arm64.zip":
        print(a.get("browser_download_url", ""))
        break
')
SHA_URL=$(printf '%s' "$RELEASE_JSON" | python3 -c '
import json, sys
for a in json.load(sys.stdin).get("assets", []):
    if a.get("name") == "WezTermGlow-macos-arm64.zip.sha256":
        print(a.get("browser_download_url", ""))
        break
')

if [ -z "$TAG" ] || [ -z "$ZIP_URL" ] || [ -z "$SHA_URL" ]; then
  log "ERROR: Latest release on $REPO is missing expected macOS assets."
  exit 1
fi

INSTALLED_TAG=""
if [ -f "$STATE_FILE" ]; then
  INSTALLED_TAG=$(tr -d '[:space:]' < "$STATE_FILE")
fi

if [ "$MODE" = "check" ]; then
  log "target=$TARGET_APP installed=${INSTALLED_TAG:-none} latest=$TAG"
  exit 0
fi

if [ "$MODE" != "force" ] && [ "$INSTALLED_TAG" = "$TAG" ] && [ -d "$TARGET_APP" ]; then
  log "Already up to date ($TAG at $TARGET_APP)."
  exit 0
fi

log "Updating $TARGET_APP: ${INSTALLED_TAG:-none} -> $TAG"

TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/wezterm-glow-update.XXXXXX")
trap 'rm -rf "$TMP_DIR"' EXIT

curl -fsSL --connect-timeout 15 --max-time 300 -o "$TMP_DIR/WezTermGlow-macos-arm64.zip" "$ZIP_URL"
curl -fsSL --connect-timeout 15 --max-time 30  -o "$TMP_DIR/WezTermGlow-macos-arm64.zip.sha256" "$SHA_URL"

# Verify SHA-256 checksum strictly before unpacking
(cd "$TMP_DIR" && shasum -a 256 -c WezTermGlow-macos-arm64.zip.sha256)

# Unpack preserving macOS bundle metadata
ditto -x -k "$TMP_DIR/WezTermGlow-macos-arm64.zip" "$TMP_DIR/unpacked"
STAGED_APP="$TMP_DIR/unpacked/WezTerm.app"
if [ ! -d "$STAGED_APP" ]; then
  log "ERROR: Archive did not contain WezTerm.app"
  exit 1
fi

# Adjust bundle identity when installed side-by-side (e.g. WezTermGlow.app)
APP_BASENAME=$(basename "$TARGET_APP")
if [ "$APP_BASENAME" != "WezTerm.app" ]; then
  BUNDLE_NAME="${APP_BASENAME%.app}"
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.github.wez.wezterm-glow" "$STAGED_APP/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Set :CFBundleName $BUNDLE_NAME" "$STAGED_APP/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName $BUNDLE_NAME" "$STAGED_APP/Contents/Info.plist"
fi

# Clear quarantine xattrs, re-sign cleanly, and verify
xattr -cr "$STAGED_APP"
codesign --force --deep --sign - "$STAGED_APP"
codesign --verify --deep --strict "$STAGED_APP"

# Smoke-test binary before swapping
NEW_VERSION=$("$STAGED_APP/Contents/MacOS/wezterm" --version)
log "Verified binary: $NEW_VERSION"

# Atomic swap without killing any running terminal session
PARENT_DIR=$(dirname "$TARGET_APP")
BACKUP_APP="${PARENT_DIR}/.${APP_BASENAME}.prev.$$"
STAGED_SAME_FS="${PARENT_DIR}/.${APP_BASENAME}.new.$$"

# Move onto the same filesystem first so rename(2) is atomic
rm -rf "$STAGED_SAME_FS" "$BACKUP_APP"
mv "$STAGED_APP" "$STAGED_SAME_FS"

if [ -d "$TARGET_APP" ]; then
  mv "$TARGET_APP" "$BACKUP_APP"
fi

if mv "$STAGED_SAME_FS" "$TARGET_APP"; then
  rm -rf "$BACKUP_APP"
  # Refresh Finder / Dock icon cache for the updated bundle
  touch "$TARGET_APP"
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$TARGET_APP" >/dev/null 2>&1 || true
else
  # Roll back if final rename somehow failed
  if [ -d "$BACKUP_APP" ]; then
    mv "$BACKUP_APP" "$TARGET_APP" || true
  fi
  rm -rf "$STAGED_SAME_FS"
  log "ERROR: Swap failed; restored previous $TARGET_APP"
  exit 1
fi

printf '%s\n' "$TAG" > "$STATE_FILE"
log "Successfully updated $TARGET_APP to $TAG ($NEW_VERSION)"
notify_user "${APP_BASENAME%.app} Updated" "Updated to $TAG — relaunch when ready."
