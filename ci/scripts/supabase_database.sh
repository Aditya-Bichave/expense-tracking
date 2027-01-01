#!/usr/bin/env bash
#
# Brings the live Supabase database up to date with supabase/migrations.
#
#   check  shows what is recorded, what is already there and what would run.
#          Changes nothing.
#   adopt  records migrations that are already in the database but were applied
#          by hand. Changes only the history table.
#   apply  runs the migrations that are new. Each one runs in a transaction, so
#          a failure leaves no half-finished migration behind.
#
# `apply` stops if it finds unrecorded migrations whose objects already exist.
# Running those again could fail half-way through the list, or replace current
# functions with older ones.
#
# Needs: SUPABASE_ACCESS_TOKEN, SUPABASE_TARGET (the project ref).
set -euo pipefail

MODE=${1:?usage: supabase_database.sh check|adopt|apply}
TARGET=${SUPABASE_TARGET:?SUPABASE_TARGET is required}
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
MIGRATIONS="$HERE/../../supabase/migrations"
SUMMARY=${GITHUB_STEP_SUMMARY:-/dev/null}

say() { echo "$1"; echo "$1" >> "$SUMMARY"; }
fail() { echo "::error::$1"; echo "**Stopped:** $1" >> "$SUMMARY"; exit 1; }

# Prints the single column of a read-only query, one value per line.
query() {
  supabase db query "$@" --read-only --agent=no -o json --remote="$TARGET" |
    node -e '
      const out = require("fs").readFileSync(0, "utf8").trim();
      if (!out) process.exit(1); // the CLI has already printed why
      for (const row of JSON.parse(out)) console.log(Object.values(row)[0]);
    '
}

# Assigned on its own line: inside [[ ]] a failed query would not stop the script
# and would look like a database without history.
recorded=""
has_history=$(query "SELECT to_regclass('supabase_migrations.schema_migrations') IS NOT NULL AS found")
if [[ $has_history == true ]]; then
  recorded=$(query "SELECT version FROM supabase_migrations.schema_migrations ORDER BY version")
fi
present=$(query --file "$HERE/migration_markers.sql")

has() { grep -qxF "$2" <<< "$1"; }

adoptable=() pending=() gap=""
say "| Migration | Recorded | In the database | Next step |"
say "| --- | --- | --- | --- |"
for file in "$MIGRATIONS"/*.sql; do
  name=$(basename "$file" .sql); version=${name%%_*}
  rec=no; there=no; step=run
  if has "$recorded" "$version"; then rec=yes; fi
  if has "$present" "$version"; then there=yes; fi
  if [[ $rec == yes ]]; then
    there="-"; step="-"
  elif [[ $there == yes ]]; then
    step=record; adoptable+=("$version")
    if (( ${#pending[@]} > 0 )); then gap=${pending[0]}; fi
  else
    pending+=("$version")
  fi
  say "| $name | $rec | $there | $step |"
done
say ""

if [[ -z $recorded && -z $present ]]; then
  fail "This database has none of the app's tables. Check that it is the right project; see docs/core/KNOWN_PITFALLS.md for setting up a new one."
fi

case $MODE in
  check)
    say "${#adoptable[@]} to record, ${#pending[@]} to run. Nothing was changed."
    ;;
  adopt)
    if (( ${#adoptable[@]} == 0 )); then say "Nothing to record."; exit 0; fi
    if [[ -n $gap ]]; then
      fail "$gap is missing although later migrations are present. Compare the database by hand before recording anything."
    fi
    supabase migration repair "${adoptable[@]}" --status applied --yes --remote="$TARGET"
    say "Recorded ${#adoptable[@]} migration(s) as applied."
    ;;
  apply)
    if (( ${#adoptable[@]} > 0 )); then
      fail "${#adoptable[@]} migration(s) are in the database but not recorded. Run this workflow once with the task 'adopt-migration-history'; see docs/core/DEPLOYMENT.md."
    fi
    if (( ${#pending[@]} == 0 )); then say "The database is up to date."; exit 0; fi
    supabase db push --skip-vault --yes --remote="$TARGET"
    say "Ran ${#pending[@]} migration(s)."
    ;;
  *) fail "Unknown mode '$MODE'." ;;
esac
