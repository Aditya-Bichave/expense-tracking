#!/bin/bash
# Runs the E2E tests, building the web app first when it has changed.
#
#   ./run_e2e.sh                          everything
#   ./run_e2e.sh tests/auth.spec.js       one file
#   ./run_e2e.sh -g "@flow:budget"        one flow
#   ./run_e2e.sh --skip-build             with the build that is there
#   ./run_e2e.sh --rebuild                with a new build in any case
#   ./run_e2e.sh --build-only             only build
#   ./run_e2e.sh --headed | --ui          in a window
#
# --skip-deps (or E2E_SKIP_DEPS=1) leaves installing the browser to the caller.
set -e
exec node "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/ci/e2e/run.js" "$@"
