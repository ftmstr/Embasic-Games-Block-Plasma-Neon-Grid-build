#!/usr/bin/env bash
# Android API 35 emulator: install debug APK, seed schema-v1 snapshot,
# verify real Flutter UI restore and force-stop/relaunch preservation.
set -euo pipefail
PACKAGE='com.embasicgames.block_plasma_neon_grid'
ACTIVITY="$PACKAGE/.MainActivity"
APK="$(find downloaded-apk -type f -name 'app-debug.apk' -print -quit)"
if [[ -z "$APK" || ! -s "$APK" ]]; then
  echo 'SMOKE-FAIL: APK missing'; exit 2
fi
TMP="$(mktemp -d)"
UI_XML="$TMP/window.xml"
SHOT_DIR="${GITHUB_WORKSPACE:-.}/android-gameplay-screens"
mkdir -p "$SHOT_DIR"
DIAG="$SHOT_DIR/diagnostics"
mkdir -p "$DIAG"
SELECTOR="$(dirname "${BASH_SOURCE[0]}")/native_ui_selector.py"
SELFTEST="$(dirname "${BASH_SOURCE[0]}")/test_native_ui_selector.py"
EVIDENCE="$(dirname "${BASH_SOURCE[0]}")/native_capture_evidence.py"
EVIDENCE_TEST="$(dirname "${BASH_SOURCE[0]}")/test_native_capture_evidence.py"
CAPTURE_SEQ=0
WIDTH=0
HEIGHT=0
CHECKPOINT=bootstrap
on_exit() {
  local status=$?
  trap - EXIT
  if (( status != 0 )); then
    set +e
    printf 'exit=%s checkpoint=%s\n' "$status" "$CHECKPOINT" > "$DIAG/failure.txt"
    timeout 15s adb exec-out screencap -p > "$DIAG/failure.png" 2>> "$DIAG/failure.txt"
    # Unique path: never use a previous hierarchy as failure evidence.
    local remote="/sdcard/bp-ng-failure-$(basename "$TMP").xml"
    if timeout 15s adb shell uiautomator dump "$remote" >> "$DIAG/failure.txt" 2>&1 &&
       timeout 15s adb exec-out cat "$remote" > "$DIAG/failure.xml.tmp" 2>> "$DIAG/failure.txt" &&
       python3 "$SELECTOR" "$DIAG/failure.xml.tmp" validate 1 1 >> "$DIAG/failure.txt" 2>&1; then
      mv "$DIAG/failure.xml.tmp" "$DIAG/failure.xml"
    else
      rm -f "$DIAG/failure.xml.tmp"
      echo 'fresh failure XML unavailable' >> "$DIAG/failure.txt"
    fi
    timeout 5s adb shell rm -f "$remote" >> "$DIAG/failure.txt" 2>&1
    timeout 10s adb shell wm size >> "$DIAG/failure.txt" 2>&1
    timeout 10s adb shell wm density >> "$DIAG/failure.txt" 2>&1
    timeout 10s adb shell dumpsys activity activities | grep -F "$PACKAGE" | tail -n 20 >> "$DIAG/failure.txt"
    timeout 10s adb shell run-as "$PACKAGE" cat files/game-state.json > "$DIAG/failure-game-state.json" 2>> "$DIAG/failure.txt"
    timeout 10s adb logcat -d -s flutter:I '*:S' | grep 'BP-NG-GESTURE' | tail -n 100 > "$DIAG/failure-gestures.txt"
  fi
  rm -rf "$TMP"
  exit "$status"
}
trap on_exit EXIT
python3 "$SELFTEST" 2>&1 | tee "$DIAG/selector-selftest.log"
python3 "$EVIDENCE_TEST" 2>&1 | tee "$DIAG/evidence-selftest.log"
capture_screen() {
  local name="$1"
  local output="$SHOT_DIR/$name.png"
  sleep 1
  adb exec-out screencap -p > "$output"
  python3 - "$output" <<'PY'
import os,sys
path=sys.argv[1]
with open(path,'rb') as f: signature=f.read(8)
assert signature == bytes.fromhex('89504e470d0a1a0a'), 'not a genuine PNG'
assert os.path.getsize(path)>10000, 'empty screen capture'
print('REAL-ANDROID-SCREENSHOT-PASS', os.path.basename(path),os.path.getsize(path))
PY
}
adb wait-for-device
adb install -r "$APK"
adb shell pm path "$PACKAGE" | grep -q 'package:'
echo 'SMOKE-APK-INSTALLED'
python3 - "$TMP/fixture.json" <<'PY'
import json,sys
snapshot = dict(schemaVersion=1,board=[1]+[None]*63,
                tray=['single','double_h','triple_v'],
                score=73,bestScore=100,combo=0,
                rngState=314159265,turnId=9,gameOver=False)
with open(sys.argv[1],'w',encoding='utf-8') as f:
    json.dump(snapshot,f)
PY
adb shell am start -W -n "$ACTIVITY"
sleep 4
adb shell pidof "$PACKAGE" >/dev/null
adb shell am force-stop "$PACKAGE"
adb push "$TMP/fixture.json" /data/local/tmp/bp-ng-fixture.json >/dev/null
adb shell run-as "$PACKAGE" cp /data/local/tmp/bp-ng-fixture.json files/game-state.json
adb shell run-as "$PACKAGE" cat files/game-state.json > "$TMP/seeding.json"
python3 - "$TMP/fixture.json" "$TMP/seeding.json" <<'PY'
import json,sys
with open(sys.argv[1],encoding='utf-8') as f: wanted=json.load(f)
with open(sys.argv[2],encoding='utf-8') as f: actual=json.load(f)
assert actual == wanted
PY
echo 'SMOKE-APP-SANDBOX-SEED-PASS'
capture_ui() {
  CAPTURE_SEQ=$((CAPTURE_SEQ + 1))
  local remote="/sdcard/bp-ng-$(basename "$TMP")-$CAPTURE_SEQ.xml"
  local partial="$UI_XML.partial" dimensions
  rm -f "$UI_XML" "$partial"
  if ! timeout 20s adb shell uiautomator dump "$remote" >> "$DIAG/capture.log" 2>&1 ||
     ! timeout 20s adb exec-out cat "$remote" > "$partial" 2>> "$DIAG/capture.log"; then
    echo "SMOKE-CAPTURE-FAIL sequence=$CAPTURE_SEQ dump/read" >&2
    timeout 5s adb shell rm -f "$remote" >/dev/null 2>&1 || true
    rm -f "$partial"
    return 1
  fi
  timeout 5s adb shell rm -f "$remote" >/dev/null 2>&1 || true
  if ! dimensions="$(timeout 10s adb shell wm size | tr -d '\r' | sed -nE 's/^(Physical|Override) size: ([0-9]+)x([0-9]+)$/\2 \3/p' | tail -n 1)" || [[ -z "$dimensions" ]]; then
    echo 'SMOKE-CAPTURE-FAIL viewport' >&2
    rm -f "$partial"
    return 1
  fi
  read -r WIDTH HEIGHT <<< "$dimensions"
  if ! python3 "$SELECTOR" "$partial" validate "$WIDTH" "$HEIGHT" >> "$DIAG/capture.log" 2>&1; then
    echo "SMOKE-CAPTURE-FAIL sequence=$CAPTURE_SEQ XML invalid" >&2
    rm -f "$partial"
    return 1
  fi
  mv "$partial" "$UI_XML"
  echo "SMOKE-CAPTURE-PASS sequence=$CAPTURE_SEQ viewport=${WIDTH}x${HEIGHT}" >> "$DIAG/capture.log"
}
locate_ui() {
  local role=semantic
  if [[ "$1" == PLAY ]]; then role=action; fi
  python3 "$SELECTOR" "$UI_XML" "$role" "$WIDTH" "$HEIGHT" "$1"
}
wait_ui() {
  local needle="$1" attempt
  for attempt in $(seq 1 14); do
    if capture_ui; then
      if [[ "$needle" == SCORE\ * ]]; then
        if python3 "$SELECTOR" "$UI_XML" classic "$WIDTH" "$HEIGHT" "${needle#SCORE }"; then return 0; fi
      elif locate_ui "$needle" >/dev/null; then return 0; fi
    fi
    echo "SMOKE-WAIT attempt=$attempt label=$needle" >&2
    sleep 2
  done
  echo "SMOKE-FAIL: UI text or route not found: $needle"
  return 1
}
# Diagnostic files live below the nine canonical root PNGs.
# The early PNG and later XML are deliberately distinct diagnostic events.
stamp() {
  python3 "$EVIDENCE" stamp "$1" "$2" "$3"
}
tap_play() {
  local sequence="$1" click x y ev="$DIAG/d008d-$1"
  mkdir -p "$ev"
  CHECKPOINT="$sequence-pre-tap"
  stamp "$ev" 0 pre_xml_begin
  capture_ui
  stamp "$ev" 0 pre_xml_end
  click="$(locate_ui 'PLAY')"
  read -r x y <<< "$click"
  cp "$UI_XML" "$DIAG/$sequence-pre-tap.xml"
  cp "$UI_XML" "$ev/pre.xml"
  stamp "$ev" 0 pre_png_begin
  timeout 20s adb exec-out screencap -p > "$DIAG/$sequence-pre-tap.png"
  stamp "$ev" 0 pre_png_end
  cp "$DIAG/$sequence-pre-tap.png" "$ev/pre.png"
  adb shell run-as "$PACKAGE" cat files/game-state.json > "$DIAG/$sequence-pre-tap.json"
  echo "SMOKE-TAP sequence=$sequence label=PLAY point=$x,$y viewport=$WIDTH x $HEIGHT" | tee -a "$DIAG/taps.log"
  CHECKPOINT="$sequence-post-tap"
  stamp "$ev" 0 tap_begin
  timeout 20s adb shell input tap "$x" "$y"
  stamp "$ev" 0 tap_end
  stamp "$ev" 0 early_png_begin
  timeout 20s adb exec-out screencap -p > "$DIAG/$sequence-post-tap.png"
  stamp "$ev" 0 early_png_end
  cp "$DIAG/$sequence-post-tap.png" "$ev/early-post-input.png"
  stamp "$ev" 0 later_xml_begin
  capture_ui
  stamp "$ev" 0 later_xml_end
  cp "$UI_XML" "$DIAG/$sequence-post-tap.xml"
  cp "$UI_XML" "$ev/later-post-input.xml"
}
capture_verified_classic() {
  local sequence="$1" score="$2" name="$3" attempt
  local ev="$DIAG/d008d-$1" folder
  CHECKPOINT="$sequence-visual-bracket"
  for attempt in 1 2 3; do
    folder="$ev/attempt-$attempt"
    mkdir -p "$folder"
    stamp "$ev" "$attempt" before_xml_begin
    if ! capture_ui; then continue; fi
    stamp "$ev" "$attempt" before_xml_end
    cp "$UI_XML" "$folder/before.xml"
    stamp "$ev" "$attempt" png_begin
    if ! timeout 20s adb exec-out screencap -p > "$folder/frame.png"; then continue; fi
    stamp "$ev" "$attempt" png_end
    stamp "$ev" "$attempt" after_xml_begin
    if ! capture_ui; then continue; fi
    stamp "$ev" "$attempt" after_xml_end
    cp "$UI_XML" "$folder/after.xml"
    if python3 "$EVIDENCE" verify "$ev" "$attempt" "$score" 2>&1 | tee "$folder/verifier.log"; then
      timeout 10s adb shell run-as "$PACKAGE" cat files/game-state.json > "$folder/after-state.json"
      python3 - "$DIAG/$sequence-accepted.json" "$folder/after-state.json" <<'PY'
import json,sys
with open(sys.argv[1]) as a, open(sys.argv[2]) as b:
    if json.load(a)!=json.load(b):
        raise SystemExit('D008D disk state changed during capture')
PY
      cp "$folder/frame.png" "$SHOT_DIR/$name.png"
      cmp "$folder/frame.png" "$SHOT_DIR/$name.png"
      echo "REAL-ANDROID-SCREENSHOT-PASS $name.png $(wc -c < "$SHOT_DIR/$name.png")"
      return 0
    fi
    echo "D008D-BRACKET-REJECT sequence=$sequence attempt=$attempt"
  done
  echo "D008D-BRACKET-FAIL sequence=$sequence" >&2
  return 1
}
verify_restore_snapshot() {
  local sequence="$1" expected="$2"
  cp "$UI_XML" "$DIAG/$sequence-accepted.xml"
  adb shell run-as "$PACKAGE" cat files/game-state.json > "$DIAG/$sequence-accepted.json"
  python3 - "$expected" "$DIAG/$sequence-accepted.json" <<'PY2'
import json,sys
with open(sys.argv[1],encoding='utf-8') as f: wanted=json.load(f)
with open(sys.argv[2],encoding='utf-8') as f: actual=json.load(f)
assert actual == wanted, 'restore snapshot differs from expected committed state'
print('SMOKE-EXACT-RESTORE-SNAPSHOT-PASS')
PY2
}
launch_and_check() {
  local sequence="$1"
  adb shell am start -W -n "$ACTIVITY"
  wait_ui 'PLAY'
  if [[ "$sequence" == "first" ]]; then capture_screen "01-real-android-home"; fi
  tap_play "$sequence"
  wait_ui 'SCORE 73'
  verify_restore_snapshot "$sequence" "$TMP/fixture.json"
  adb shell pidof "$PACKAGE" >/dev/null
  if [[ "$sequence" == "first" ]]; then
    capture_verified_classic "$sequence" 73 "02-real-android-gameplay-score73"
  else
    capture_verified_classic "$sequence" 73 "03-real-android-gameplay-restored"
  fi
  echo 'SMOKE-RESTORE-SCORE-73-PASS'
}
launch_and_check first
adb shell input keyevent KEYCODE_HOME
sleep 2
adb shell am force-stop "$PACKAGE"
launch_and_check second
adb shell run-as "$PACKAGE" cat files/game-state.json > "$TMP/reopened.json"
python3 - "$TMP/reopened.json" <<'PY'
import json,sys
with open(sys.argv[1],encoding='utf-8') as f: state=json.load(f)
assert state['score']==73
assert state['rngState']==314159265
assert state['turnId']==9
assert len(state['board'])==64 and len(state['tray'])==3
print('SMOKE-RNG-TURN-SCHEMA-PASS')
PY
echo 'EMULATOR_SAVE_PASS'


# Exercise a real Android touchscreen drag after the deterministic restore
# smoke; never mutate the save JSON to fake an accepted player move.
# Keep only BP-NG-GESTURE Flutter debug output (no phone/app private logs).
capture_gesture_trace() {
  local checkpoint="$1"
  local line
  echo "SMOKE-GESTURE-TRACE-BEGIN $checkpoint"
  line="$(adb logcat -d -s flutter:I '*:S' 2>/dev/null | grep 'BP-NG-GESTURE' | tail -n 100 || true)"
  if [[ -n "$line" ]]; then
    printf '%s\n' "$line"
  else
    echo 'SMOKE-GESTURE-TRACE-EMPTY'
  fi
  echo "SMOKE-GESTURE-TRACE-END $checkpoint"
}
CHECKPOINT=positive-drag
adb logcat -c || true
wait_ui 'Tray slot 1'
wait_ui 'Drop cell row 8 column 8'
capture_ui
origin="$(locate_ui 'Tray slot 1')"
destination="$(locate_ui 'Drop cell row 8 column 8')"
read -r from_x from_y <<< "$origin"
read -r to_x to_y <<< "$destination"
echo "DRAG-POINTER-FROM $from_x $from_y TO $to_x $to_y"
adb shell input touchscreen draganddrop "$from_x" "$from_y" "$to_x" "$to_y" 1800
capture_gesture_trace 'positive-drag'
if ! wait_ui 'SCORE 78'; then
  capture_gesture_trace 'positive-drag-failed'
  echo 'SMOKE-DRAG-FAIL: capturing the untouched/changed game state'
  capture_screen 'diagnostics/diagnostic-failed-native-drag'
  adb shell run-as "$PACKAGE" cat files/game-state.json || true
  exit 1
fi
echo 'SMOKE-REAL-DRAG-UI-SCORE-78-PASS'

verify_drag_save() {
  local output="$1"
  for _ in $(seq 1 12); do
    adb shell run-as "$PACKAGE" cat files/game-state.json > "$output"
    if python3 - "$output" <<'PY'
import json,sys
with open(sys.argv[1], encoding="utf-8") as f: s=json.load(f)
assert s['schemaVersion']==1 and s['score']==78 and s['bestScore']==100
assert s['turnId']==10 and s['rngState']==314159265 and s['combo']==0
assert len(s['board'])==64 and s['board'][0]==1 and s['board'][63]==1
assert sum(v is not None for v in s['board'])==2
assert s['tray']==[None,'double_h','triple_v']
PY
    then
      return 0
    fi
    sleep 1
  done
  echo "SMOKE-FAIL: actual draggable did not produce canonical saved move"
  return 1
}
verify_drag_save "$TMP/drag-committed.json"
echo 'SMOKE-REAL-DRAG-DISK-SNAPSHOT-PASS'
capture_screen "04-real-android-gameplay-after-drag"

adb shell am force-stop "$PACKAGE"
adb shell am start -W -n "$ACTIVITY"
wait_ui 'PLAY'
tap_play drag-relaunch
wait_ui 'SCORE 78'
verify_restore_snapshot drag-relaunch "$TMP/drag-committed.json"
verify_drag_save "$TMP/drag-relaunched.json"
python3 - "$TMP/drag-committed.json" "$TMP/drag-relaunched.json" <<'PY'
import json,sys
with open(sys.argv[1], encoding='utf-8') as f: before=json.load(f)
with open(sys.argv[2], encoding='utf-8') as f: after=json.load(f)
assert before==after, 'cold relaunch changed committed state'
PY
capture_verified_classic drag-relaunch 78 "05-real-android-gameplay-drag-restored"
echo 'SMOKE-REAL-DRAG-RELAUNCH-RNG-TURN-BOARD-PASS'

# Negative native acceptance tests: a rejected placement must not mutate
# score, turn or local snapshot, even after UI callbacks are delivered.
check_rejected_native_drag() {
  local label="$1" from_slot="$2" release_x="$3" release_y="$4"
  local start_x start_y
  CHECKPOINT="negative-$label"
  capture_ui
  read -r start_x start_y <<< "$(locate_ui "Tray slot $from_slot")"
  adb shell run-as "$PACKAGE" cat files/game-state.json > "$TMP/negative-before.json"
  echo "DRAG-NEGATIVE-$label FROM $start_x $start_y TO $release_x $release_y"
  adb logcat -c || true
  adb shell input touchscreen draganddrop "$start_x" "$start_y" "$release_x" "$release_y" 1800
  capture_gesture_trace "negative-$label"
  wait_ui 'SCORE 78'
  sleep 1
  adb shell run-as "$PACKAGE" cat files/game-state.json > "$TMP/negative-after.json"
  python3 - "$TMP/negative-before.json" "$TMP/negative-after.json" <<'PY'
import json,sys
with open(sys.argv[1],encoding='utf-8') as f: before=json.load(f)
with open(sys.argv[2],encoding='utf-8') as f: after=json.load(f)
assert before == after, 'illegal/outside native drop mutated disk state'
assert after['score']==78 and after['turnId']==10
PY
  echo "SMOKE-NEGATIVE-$label-STATE-UNCHANGED-PASS"
}
capture_ui
read -r bad_x bad_y <<< "$(locate_ui 'Drop cell row 1 column 1')"
check_rejected_native_drag 'OCCUPIED' 2 "$bad_x" "$bad_y"
check_rejected_native_drag 'OUTSIDE' 2 "$from_x" 220

# Device-size QA: force well-defined dp-like viewport via 160dpi. The
# canonical dimensions come from 05 UI Design and 09 QA plans.
for viewport in '320 640' '360 800' '393 873' '412 915'; do
  read -r width height <<< "$viewport"
  CHECKPOINT="responsive-${width}x${height}"
  adb shell wm size "${width}x${height}"
  adb shell wm density 160
  sleep 2
  wait_ui 'SCORE 78'
  wait_ui 'Drop cell row 8 column 8'
  wait_ui 'Tray slot 2'
  capture_screen "responsive-${width}x${height}"
  python3 - "$SHOT_DIR/responsive-${width}x${height}.png" "$width" "$height" <<'PY'
import struct,sys
path,width,height=sys.argv[1],int(sys.argv[2]),int(sys.argv[3])
with open(path,'rb') as f:
    png=f.read(24)
assert png[:8] == bytes.fromhex('89504e470d0a1a0a')
assert struct.unpack('>II',png[16:24]) == (width,height), (
    'screenshot size mismatch',png[16:24],width,height)
print('EMULATOR-RESPONSIVE-VIEWPORT-PASS',width,height)
PY
done
adb shell wm size reset
adb shell wm density reset
echo 'EMULATOR-ALL-RESPONSIVE-SIZES-PASS'
python3 "$EVIDENCE" negative-controls "$SHOT_DIR" 2>&1 | tee "$DIAG/d008d-actual-controls.log"
(cd "$SHOT_DIR" && find diagnostics -type f -print0 | sort -z | xargs -0 sha256sum > D008D_DIAGNOSTICS_SHA256SUMS.txt)
git rev-parse HEAD > "$SHOT_DIR/D008D_SOURCE_HEAD.txt"
