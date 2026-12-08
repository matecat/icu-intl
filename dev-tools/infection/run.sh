#!/usr/bin/env bash
# `composer infection`: runs Infection on the lines of src/ changed since INFECTION_BASE
# (default: origin/main), through infection.sh, the mutation script of test-guard. That script
# is a byte-for-byte copy of scripts/mutation/infection.sh of Ostico/test-guard (version 2): do
# not edit it here; to update it, copy the new version over it. This wrapper only sets what the
# script needs, so it can run without environment variables.
#
# Arguments go to Infection unchanged. The report is written to tmp/infection/infection.json,
# the file infection.json5 and the CI workflow use as well.
#
# Example: INFECTION_BASE=HEAD~3 dev-tools/infection/run.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

# MUTATION_BASE, when set, wins over INFECTION_BASE.
export MUTATION_BASE="${MUTATION_BASE:-${INFECTION_BASE:-origin/main}}"
export MUTATION_REPORT="${MUTATION_REPORT:-tmp/infection/infection.json}"

exec dev-tools/infection/infection.sh "$@"
