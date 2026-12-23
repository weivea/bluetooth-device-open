#!/usr/bin/env bash
set -euo pipefail

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "xcodegen is required. Install with: brew install xcodegen" >&2
  exit 1
fi

xcodegen generate

# Preserve automatic local Apple Development team signing inside the gitignored Xcode project
# without hardcoding any personal Team ID in tracked project.yml.
TEAM_ID="${DEVELOPMENT_TEAM:-}"
if [ -z "${TEAM_ID}" ]; then
  TEAM_ID="$(security find-certificate -c 'Apple Development' -p 2>/dev/null \
    | openssl x509 -noout -subject 2>/dev/null \
    | sed -n 's/.*OU *= *\([A-Z0-9]\{10\}\).*/\1/p' | head -n 1 || true)"
fi
if [ -n "${TEAM_ID}" ] && [ -f BluetoothDevicesOpen.xcodeproj/project.pbxproj ]; then
  sed -i '' "s/DEVELOPMENT_TEAM = \"\";/DEVELOPMENT_TEAM = ${TEAM_ID};/g" BluetoothDevicesOpen.xcodeproj/project.pbxproj
  echo "Generated BluetoothDevicesOpen.xcodeproj (local DEVELOPMENT_TEAM=${TEAM_ID})"
else
  echo "Generated BluetoothDevicesOpen.xcodeproj"
fi
