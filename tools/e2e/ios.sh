#!/usr/bin/env bash
# Run the shared Maestro flows against the iOS app on a simulator.
#
#   tools/e2e/ios.sh <simulator udid> [flow ...]     e.g. tools/e2e/ios.sh $UDID m1_identity smoke
#   OUT=dir                                          keep the logs and screenshots there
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
python3 -I ios_flows.py "$OUT/flows"

export MAESTRO_CLI_NO_ANALYTICS=1 MAESTRO_CLI_ANALYSIS_NOTIFICATION_DISABLED=true
flows=("$@")
[ ${#flows[@]} -gt 0 ] || flows=(smoke m1_identity m2_ledger m3_goals m4_tasks m5_allowance m6_wallet_growth m7_settings m8_backup m9_task_proposal)
failed=0
shared=~/Library/Developer/CoreSimulator/Devices/"$udid"/data/Containers/Shared/AppGroup
for flow in "${flows[@]}"; do
  # A backup exported by an earlier run makes the save screen ask about replacing it.
  rm -f "$shared"/*/"File Provider Storage"/cacao-*.cacao
  (cd "$OUT" && mise exec java@temurin-17 github:mobile-dev-inc/maestro@cli-2.14.0 -- \
    maestro --device "$udid" test --no-ansi -e LANG="${LANG_CODE:-en}" \
    --test-output-dir "$OUT/$flow" "flows/$flow.yaml") >"$OUT/$flow.log" 2>&1
  code=$?
  [ $code -eq 0 ] && echo "pass  $flow" || { echo "FAIL  $flow  ($OUT/$flow.log)"; failed=1; }
done
exit $failed
