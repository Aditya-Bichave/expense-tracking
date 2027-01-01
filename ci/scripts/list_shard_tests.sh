#!/usr/bin/env bash
#
# Prints the test files that belong to one shard, one per line.
#
# `flutter test --total-shards` is not used because it splits the tests inside
# every file: each shard then compiles the whole suite to run a quarter of it.
#
# Files are dealt out in turn rather than in blocks, so slow folders are spread
# over all shards.
#
# Usage: list_shard_tests.sh <shard-index> <total-shards>
set -euo pipefail

INDEX=${1:?shard index required}
TOTAL=${2:?total shards required}

if (( INDEX < 0 || INDEX >= TOTAL )); then
  echo "Shard index $INDEX is outside 0..$((TOTAL - 1))" >&2
  exit 1
fi

find test -name '*_test.dart' | LC_ALL=C sort |
  awk -v i="$INDEX" -v n="$TOTAL" '(NR - 1) % n == i'
