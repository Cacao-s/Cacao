#!/usr/bin/env bash
# Run the shared Maestro flows against the iOS app on a simulator.
#
#   tools/e2e/ios.sh <simulator udid> [flow ...]     e.g. tools/e2e/ios.sh $UDID m1_identity smoke
#   OUT=dir                                          keep the logs and screenshots there
#
# google_backup runs only when named. It starts fake_google.py, and the build must have a
# GOOGLE_CLIENT_ID (any value works: xcodebuild ... GOOGLE_CLIENT_ID=1-e2e.apps.googleusercontent.com).
#
# The flows are written with Android ids. This copies them and swaps what iOS does differently:
# the app id, the system back button, alert buttons (found by text) and the keyboard's Done button.
# Needs a debug build installed (make ios-run) and Maestro (mise installs it).
set -uo pipefail
cd "$(dirname "$0")"

udid="${1:?usage: ios.sh <simulator udid> [flow ...]}"
shift
OUT="${OUT:-$(mktemp -d)}"
mkdir -p "$OUT/flows"
if [[ " $* " == *" google_backup "* ]]; then
  export FAKE_GOOGLE=http://127.0.0.1:8932
  python3 -I fake_google.py 8932 >"$OUT/fake_google.log" 2>&1 &
  trap "kill $!" EXIT
fi
python3 -I ios_flows.py "$OUT/flows"

export MAESTRO_CLI_NO_ANALYTICS=1 MAESTRO_CLI_ANALYSIS_NOTIFICATION_DISABLED=true
flows=("$@")
[ ${#flows[@]} -gt 0 ] || flows=(smoke m1_identity m2_ledger m3_goals m4_tasks m5_allowance m6_wallet_growth m7_settings m8_backup m9_task_proposal)
failed=0
# Show the on-screen keyboard even when the Mac's keyboard is attached. Takes effect after a restart.
keyboard=(com.apple.keyboard.preferences AutomaticMinimizationEnabled)
if [ "$(xcrun simctl spawn "$udid" defaults read "${keyboard[@]}" 2>/dev/null)" != 0 ]; then
  xcrun simctl spawn "$udid" defaults write "${keyboard[@]}" -bool false
  xcrun simctl shutdown "$udid"
  xcrun simctl bootstatus "$udid" -b >/dev/null
fi
# "On My iPhone" in the Files app.
for group in ~/Library/Developer/CoreSimulator/Devices/"$udid"/data/Containers/Shared/AppGroup/*; do
  id=$(plutil -extract MCMMetadataIdentifier raw "$group/.com.apple.mobile_container_manager.metadata.plist")
  [ "$id" = group.com.apple.FileProvider.LocalStorage ] && files="$group/File Provider Storage"
done
for flow in "${flows[@]}"; do
  # A backup exported by an earlier run makes the save screen ask about replacing it.
  rm -f "$files"/cacao-*.cacao
  [ -z "${RESTORE:-}" ] || cp "$RESTORE" "$files/cacao-from-android.cacao"
  (cd "$OUT" && mise exec java@temurin-17 github:mobile-dev-inc/maestro@cli-2.14.0 -- \
    maestro --device "$udid" test --no-ansi -e LANG="${LANG_CODE:-en}" -e GOOGLE="${FAKE_GOOGLE:-}" -e PASSWORD="${PASSWORD:-}" \
    --test-output-dir "$OUT/$flow" "flows/$flow.yaml") >"$OUT/$flow.log" 2>&1
  code=$?
  cp "$files"/cacao-*.cacao "$OUT" 2>/dev/null
  [ $code -eq 0 ] && echo "pass  $flow" || { echo "FAIL  $flow  ($OUT/$flow.log)"; failed=1; }
done
exit $failed
