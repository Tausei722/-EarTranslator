#!/bin/zsh
# 実機でビルド → インストール → 起動まで行う（flutter run -d 相当）
#
# 使い方:
#   scripts/run-device.sh                     # つながっている最初の iPhone で実行
#   scripts/run-device.sh -d "iPhone (3)"     # 名前または ID で端末を指定
#   scripts/run-device.sh --no-apple-signin   # 「Appleでサインイン」を外して実行
#                                             # （Apple Developer の規約に未同意のときなど）
#   scripts/run-device.sh -l                  # 端末一覧を表示
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DERIVED="$HOME/Library/Developer/Xcode/DerivedData/EarTranslator-device"
DEVICE_QUERY=""
NO_APPLE_SIGNIN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    -d|--device) DEVICE_QUERY="$2"; shift 2 ;;
    --no-apple-signin) NO_APPLE_SIGNIN=1; shift ;;
    -l|--list) xcrun devicectl list devices; exit 0 ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    *) echo "不明なオプション: $1" >&2; exit 1 ;;
  esac
done

# --- 端末を選ぶ（接続中のペアリング済み iPhone） ---
JSON="$(mktemp)"
trap 'rm -f "$JSON"' EXIT
xcrun devicectl list devices --json-output "$JSON" >/dev/null 2>&1
read -r UDID COREID NAME < <(python3 -I - "$JSON" "$DEVICE_QUERY" <<'EOF'
import json, sys
data = json.load(open(sys.argv[1]))
query = sys.argv[2]
for d in data.get("result", {}).get("devices", []):
    hw, props, conn = d.get("hardwareProperties", {}), d.get("deviceProperties", {}), d.get("connectionProperties", {})
    if hw.get("platform") != "iOS" or conn.get("pairingState") != "paired" or conn.get("tunnelState") == "unavailable":
        continue
    name, udid, core = props.get("name", ""), hw.get("udid", ""), d.get("identifier", "")
    if query and query not in (name, udid, core):
        continue
    print(udid, core, name)
    break
EOF
) || true

if [[ -z "${UDID:-}" ]]; then
  echo "使える iPhone が見つかりません。ロックを解除してケーブルでつなぎ、もう一度実行してください。" >&2
  echo "端末一覧: scripts/run-device.sh -l" >&2
  exit 1
fi
echo "▶ 端末: $NAME ($UDID)"

# --- ビルド ---
EXTRA=(-allowProvisioningUpdates)
if [[ $NO_APPLE_SIGNIN -eq 1 ]]; then
  EMPTY_ENT="$DERIVED/empty.entitlements"
  mkdir -p "$DERIVED"
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n<plist version="1.0"><dict/></plist>\n' > "$EMPTY_ENT"
  EXTRA=(CODE_SIGN_ENTITLEMENTS="$EMPTY_ENT")
  echo "▶ 「Appleでサインイン」なしでビルドします（Apple ボタンは動きません）"
fi

echo "▶ ビルド中..."
set +e
xcodebuild \
  -workspace "$ROOT/EarTranslator.xcworkspace" \
  -scheme EarTranslator \
  -configuration Debug \
  -destination "id=$UDID" \
  -derivedDataPath "$DERIVED" \
  "${EXTRA[@]}" \
  build -quiet 2>&1 | grep -v "deployment target"
BUILD_STATUS=${pipestatus[1]}
set -e

APP="$DERIVED/Build/Products/Debug-iphoneos/EarTranslator.app"
if [[ $BUILD_STATUS -ne 0 || ! -d "$APP" ]]; then
  echo "✗ ビルドに失敗しました。" >&2
  echo "  「Sign in with Apple」や「PLA」のエラーなら、Apple Developer で規約に同意するか、" >&2
  echo "  --no-apple-signin を付けて実行してください。" >&2
  exit 1
fi

# --- インストールと起動 ---
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist")"
echo "▶ インストール中..."
xcrun devicectl device install app --device "$COREID" "$APP" >/dev/null
echo "▶ 起動中..."
xcrun devicectl device process launch --device "$COREID" "$BUNDLE_ID" >/dev/null
echo "✓ $NAME で起動しました"
