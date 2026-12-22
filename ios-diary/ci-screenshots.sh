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
  sleep 6
  xcrun simctl io "$UDID" screenshot "shots/$s.png" 2>/dev/null
  running=$(xcrun simctl spawn "$UDID" launchctl list)
  if [[ "$running" != *"$ID"* ]]; then
    echo "::error::$s 页启动后闪退"; fail=1
  fi
done
# 实测录音 / 识别 / 总结 / 导出。识别依赖模拟器环境，失败只报告不拦截。
DATA=$(xcrun simctl get_app_container "$UDID" $ID data)
say -v Tingting -o speech.aiff "今天下班以后和朋友去江边散步，风很舒服，我很开心。" || true
afconvert -f WAVE -d LEI16@16000 speech.aiff "$DATA/Documents/Media/speech.wav" || true
xcrun simctl terminate "$UDID" $ID || true
xcrun simctl privacy "$UDID" grant microphone $ID || true
TCC=~/Library/Developer/CoreSimulator/Devices/$UDID/data/Library/TCC/TCC.db
sqlite3 "$TCC" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,flags) VALUES ('kTCCServiceSpeechRecognition','$ID',0,2,2,1,0);" || true
xcrun simctl launch "$UDID" $ID -demoScreen selftest
for _ in $(seq 1 45); do grep -q "^完成" "$DATA/Documents/selftest.txt" 2>/dev/null && break; sleep 1; done
while IFS= read -r l; do echo "::notice::自测 $l"; done < "$DATA/Documents/selftest.txt"
# 删除压力测试：每轮从头填充示例数据再删光，跑三轮。
for n in 1 2 3; do
  rm -f "$DATA/Documents/deletetest.txt"
  xcrun simctl terminate "$UDID" $ID 2>/dev/null || true
  xcrun simctl launch "$UDID" $ID -demoScreen delete
  for _ in $(seq 1 25); do [ -f "$DATA/Documents/deletetest.txt" ] && break; sleep 1; done
  if [ "$(cat "$DATA/Documents/deletetest.txt" 2>/dev/null)" = "剩余 0" ]; then echo "::notice::删除测试第 $n 轮通过"
  else echo "::error::删除测试第 $n 轮失败: $(cat "$DATA/Documents/deletetest.txt" 2>/dev/null || echo 闪退)"; fail=1; fi
done
for k in 总结 导出 录音; do grep -q "^$k: " "$DATA/Documents/selftest.txt" || { echo "::error::自测没有通过: $k"; fail=1; }; done
mkdir -p shots/crash
cp ~/Library/Logs/DiagnosticReports/WarmDiary* shots/crash/ 2>/dev/null || true
ls -la "$DATA/Documents/Media" | tee shots/media.txt
exit $fail
