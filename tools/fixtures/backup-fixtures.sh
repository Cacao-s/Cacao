#!/usr/bin/env bash
# Rebuild shared/test-cases/android-v3*.cacao the way Android 0.1.4 writes them, then let the iOS tests
# write a backup and read it back the way Android reads it.
# Needs Java 17+, sqlite3, Xcode and BouncyCastle: set BCPROV=/path/to/bcprov-jdk18on.jar.
set -euo pipefail
cd "$(dirname "$0")/../.."

[ -f "${BCPROV:-}" ] || { echo "Set BCPROV=/path/to/bcprov-jdk18on.jar"; exit 1; }
java=(java -cp "$BCPROV" tools/fixtures/BackupFixture.java)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

hash=$("${java[@]}" hash 1234)
cat shared/db/00[123]_*.sql | sqlite3 "$work/raw.db"
sqlite3 "$work/raw.db" <<SQL
CREATE TABLE android_metadata (locale TEXT);
INSERT INTO android_metadata VALUES ('zh_TW');
INSERT INTO member(id, role, name, birthday, avatar_color, pin_hash, sort_order, created_at, updated_at) VALUES
  ('m1', 'parent', '媽媽', NULL, 'peach', '$hash', 0, '2026-12-01T00:00:00.123456Z', '2026-12-01T00:00:00.123456Z'),
  ('c1', 'child', '小安', '2017-03-12', 'mint', NULL, 1, '2026-12-01T00:00:01Z', '2026-12-01T00:00:01Z');
INSERT INTO ledger_entry(id, group_id, child_id, account, kind, amount, occurred_on, source_id, note, recorded_by, created_at)
  VALUES ('e1', 'g1', 'c1', 'savings', 'income_onetime', 1500, '2026-12-01', 'm1', '紅包', 'm1', '2026-12-01T00:00:02Z');
INSERT INTO goal(id, child_id, name, target_amount, priority, created_by, created_at, updated_at)
  VALUES ('t1', 'c1', '樂高', 600, 1, 'c1', '2026-12-01T00:00:03Z', '2026-12-01T00:00:03Z');
PRAGMA user_version = 3;
VACUUM INTO '$work/cacao.db';
SQL
"${java[@]}" pack "$work/cacao.db" shared/test-cases/android-v3.cacao
"${java[@]}" pack "$work/cacao.db" shared/test-cases/android-v3-password.cacao cacao-pw
echo "wrote shared/test-cases/android-v3.cacao and android-v3-password.cacao"

TEST_RUNNER_CACAO_IOS_BACKUP_OUT="$work" make --no-print-directory ios-test >"$work/test.log" 2>&1 \
  || { tail -60 "$work/test.log"; exit 1; }

version=$(ls shared/db/*.sql | wc -l | tr -d " ")
check() {
  "${java[@]}" unpack "$work/$1.cacao" "$work/$1.db" "${@:2}"
  local got
  got=$(sqlite3 "$work/$1.db" "PRAGMA integrity_check; PRAGMA user_version; SELECT SUM(amount) FROM ledger_entry;" | paste -sd' ' -)
  [ "$got" = "ok $version 1500" ] || { echo "$1: unexpected contents: $got"; exit 1; }
  echo "$1: readable on Android ($got)"
}
check ios-plain
check ios-password cacao-pw
