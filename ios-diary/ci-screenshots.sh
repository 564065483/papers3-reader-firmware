#!/bin/bash
# 在模拟器里启动调试版，逐页截图；任何一页启动后闪退都会让流程失败。
set -euo pipefail
APP=build/Build/Products/Debug-iphonesimulator/WarmDiary.app
ID=com.example.warmdiary
UDID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
c=[x for k in sorted(d) if 'iOS' in k for x in d[k] if x['name'].startswith('iPhone 16')]
print(c[-1]['udid'])")
mkdir -p shots
xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl install "$UDID" "$APP"
fail=0
for s in diary calendar gallery me add editor voice review draw; do
  xcrun simctl terminate "$UDID" $ID 2>/dev/null || true
  xcrun simctl launch "$UDID" $ID -demoScreen $s
  sleep 9
  xcrun simctl io "$UDID" screenshot "shots/$s.png" 2>/dev/null
  if ! xcrun simctl spawn "$UDID" launchctl list | grep -q "$ID"; then
    echo "::error::$s 页启动后闪退"; fail=1
  fi
done
mkdir -p shots/crash
cp ~/Library/Logs/DiagnosticReports/WarmDiary* shots/crash/ 2>/dev/null || true
DATA=$(xcrun simctl get_app_container "$UDID" $ID data)
ls -la "$DATA/Documents/Media" | tee shots/media.txt
exit $fail
