#!/usr/bin/env bash
# `composer test`: runs the PHPUnit suite with coverage, then Infection on the lines of src/
# changed since INFECTION_BASE (default: origin/main). Infection reuses the coverage of that
# run, so the suite runs only once. When a test fails, Infection does not run.
#
# CI runs the same steps in the tests job of .github/workflows/ci.yml.
#
# Example: INFECTION_BASE=HEAD~1 composer test
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

COVERAGE_DIR="tmp/infection/coverage"
rm -rf "$COVERAGE_DIR"

# PHPUnit picks PCOV when it is loaded; otherwise it needs Xdebug in coverage mode.
XDEBUG_MODE=coverage vendor/bin/phpunit \
    --coverage-xml="$COVERAGE_DIR/coverage-xml" \
    --log-junit="$COVERAGE_DIR/junit.xml"

dev-tools/infection/infection.sh --coverage="$COVERAGE_DIR" --skip-initial-tests
