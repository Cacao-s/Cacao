#!/opt/homebrew/bin/bash
# Back up on Android and restore on the iPhone, then the other way round, with the real apps.
#
#   tools/e2e/cross_restore.sh <simulator udid> <adb serial> <out dir>
#
# Needs both debug apps installed (the Android APK is the debug-apk artifact of the Android workflow).
# Each side builds a family (cross_seed), exports it plain and with a password, and restores the other
# side's files as a new phone (cross_restore). compare_backup.py then checks every row of every table.
# Backups already in <out dir> are used again.
set -uo pipefail
cd "$(dirname "$0")"

udid="${1:?simulator udid}" serial="${2:?adb serial}" out="${3:?out dir}"
mkdir -p "$out"
out=$(cd "$out" && pwd)
export ANDROID_SERIAL="$serial" MAESTRO_CLI_NO_ANALYTICS=1 MAESTRO_CLI_ANALYSIS_NOTIFICATION_DISABLED=true
downloads=/sdcard/Download
failed=0

result() { [ "$2" -eq 0 ] && echo "pass  $1" || { echo "FAIL  $1"; failed=1; }; }

android() {
  mise exec java@temurin-17 github:mobile-dev-inc/maestro@cli-2.14.0 -- maestro --device "$serial" \
    test --no-ansi -e PASSWORD="${PASSWORD:-}" --test-output-dir "$out/android-$2" "$1.yaml" >"$out/android-$2.log" 2>&1
  local code=$?
  result "android $2" $code
  return $code
}

iphone() {
  OUT="$out/iphone-$2" ./ios.sh "$udid" "$1" >"$out/iphone-$2.log" 2>&1
  local code=$?
  result "iphone $2" $code
  return $code
}

export_android() {
  adb shell "rm -f $downloads/cacao-*.cacao"
  android "$1" "$2" || return
  adb pull -q "$(adb shell "ls $downloads/cacao-*.cacao" | tr -d '\r')" "$out/$3.cacao" >/dev/null
}

export_iphone() {
  iphone "$1" "$2" || return
  /bin/cp -f "$out/iphone-$2"/cacao-*.cacao "$out/$3.cacao"
}

[ -s "$out/android-password.cacao" ] || (export_android cross_seed seed android-plain && export_android cross_export export-password android-password) &
[ -s "$out/iphone-password.cacao" ] || (export_iphone cross_seed seed iphone-plain && export_iphone cross_export export-password iphone-password) &
wait
for file in android-plain android-password iphone-plain iphone-password; do
  [ -s "$out/$file.cacao" ] || { echo "FAIL  no $file.cacao"; exit 1; }
done

restore_on_iphone() {
  export PASSWORD="$2"
  RESTORE="$out/$1.cacao" iphone cross_restore "restore-$1" || return
  local data
  data=$(xcrun simctl get_app_container "$udid" com.zeyanlin.cacao data)
  xcrun simctl terminate "$udid" com.zeyanlin.cacao
  python3 -I compare_backup.py "$out/android-plain.cacao" "$(fd -1 -a '^cacao\.db$' "$data")"
  result "rows: $1 on iPhone" $?
}

restore_on_android() {
  export PASSWORD="$2"
  adb shell "rm -f $downloads/cacao-*.cacao"
  adb push -q "$out/$1.cacao" $downloads/cacao-from-iphone.cacao >/dev/null
  android cross_restore "restore-$1" || return
  adb shell am force-stop com.ruru.cacao
  local db="$out/$1-on-android.db"
  for part in "" -wal; do
    adb exec-out "run-as com.ruru.cacao sh -c 'cat databases/cacao.db$part 2>/dev/null'" >"$db$part"
  done
  python3 -I compare_backup.py "$out/iphone-plain.cacao" "$db"
  result "rows: $1 on Android" $?
}

(restore_on_iphone android-plain "" ; restore_on_iphone android-password cacao-pw) >"$out/iphone.txt" &
(restore_on_android iphone-plain "" ; restore_on_android iphone-password cacao-pw) >"$out/android.txt" &
wait
cat "$out/iphone.txt" "$out/android.txt"
[ "$(command rg -c '^pass  rows' "$out/iphone.txt" "$out/android.txt" -I | awk '{ n += $1 } END { print n + 0 }')" -eq 4 ]
