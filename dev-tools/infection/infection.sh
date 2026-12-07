#!/usr/bin/env bash
# Runs Infection (PHP mutation testing) on the lines of src/ added or changed since the merge
# base with INFECTION_BASE (default: origin/main). Uncommitted changes count too.
#
# Infection is not a composer dependency: it would add its own dependency tree to every
# install of this library's dev dependencies. This script downloads the PHAR of a pinned
# release and checks its SHA-256 before it runs it, as MateCat does. To upgrade, change
# INFECTION_VERSION and INFECTION_SHA256 together.
#
# Arguments go to Infection unchanged. Examples:
#   dev-tools/infection/infection.sh
#       Infection runs the test suite itself first, to collect coverage.
#   dev-tools/infection/infection.sh --coverage=tmp/infection/coverage --skip-initial-tests
#       Reuses the coverage of a PHPUnit run, as `composer test` does.
#   INFECTION_BASE=HEAD~3 dev-tools/infection/infection.sh
#       Mutates what the last three commits changed.
#
# INFECTION_PHAR_DIR sets where the PHAR is kept (default: vendor/infection-phar).
# INFECTION_EMPTY_REPORT, when set, is a path: when there is nothing to mutate, an empty report
# in the mutation testing report schema is written there. test-guard fails on a missing report,
# and reads this one as "no mutant on the changed lines".
set -euo pipefail

INFECTION_VERSION="0.35.15"
INFECTION_SHA256="3332e52a23bacbd8dccb1311d148d7ff588e41dd59ca1a53d0a251e22812ee18"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

BASE="${INFECTION_BASE:-origin/main}"
PHAR_DIR="${INFECTION_PHAR_DIR:-$ROOT/vendor/infection-phar}"
PHAR="$PHAR_DIR/infection-$INFECTION_VERSION.phar"

sha256_of() {
    if command -v sha256sum > /dev/null; then
        sha256sum "$1" | cut -d ' ' -f 1
    else
        shasum -a 256 "$1" | cut -d ' ' -f 1
    fi
}

# Git reports a moved file that also changed as renamed (R), and Infection mutates only added
# (A) and modified (M) files, so it would skip that file. With rename detection off, git
# reports it as added, and Infection mutates the whole file. This applies to every git command
# below and to the ones Infection runs.
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=diff.renames GIT_CONFIG_VALUE_0=false

# Infection stops with an error when the diff adds no line to a source file. A change that adds
# no PHP line under src/ has nothing to mutate, so it ends here, as a success, before the PHAR
# is downloaded. The merge base is the one Infection computes too: the base itself when there
# is none, as in a shallow clone.
merge_base="$(git merge-base "$BASE" HEAD 2> /dev/null || echo "$BASE")"
# The diff is stored first, so a failing git diff (a base that does not exist, a broken
# checkout) stops the script with an error instead of reading as a change with nothing to
# mutate. grep then reads it from a string, not a pipe: with pipefail, grep -q quitting at the
# first match could fail the command that writes to it.
diff="$(git diff --unified=0 --no-color --diff-filter=AM "$merge_base" -- 'src/*.php')"
# A hunk adds lines when its new range has no count (one line) or a count above zero. The
# hunk headers are read, not the lines: an added line can itself start with "+" ("++$i;").
if ! grep -qE '^@@ -[0-9]+(,[0-9]+)? \+[0-9]+(,[1-9][0-9]*)? @@' <<< "$diff"; then
    echo "No PHP line under src/ added or changed since $BASE: nothing to mutate."
    if [[ -n "${INFECTION_EMPTY_REPORT:-}" ]]; then
        mkdir -p "$(dirname "$INFECTION_EMPTY_REPORT")"
        echo '{"schemaVersion": "2", "thresholds": {"high": 80, "low": 60}, "files": {}}' > "$INFECTION_EMPTY_REPORT"
    fi
    exit 0
fi

if [[ ! -f "$PHAR" || "$(sha256_of "$PHAR")" != "$INFECTION_SHA256" ]]; then
    mkdir -p "$PHAR_DIR"
    echo "Downloading Infection $INFECTION_VERSION"
    # Each run downloads to a file of its own, so two runs sharing PHAR_DIR never check or
    # move a file the other is still writing.
    download="$(mktemp "$PHAR_DIR/infection.phar.XXXXXX")"
    trap 'rm -f "$download"' EXIT
    curl -fsSL -o "$download" \
        "https://github.com/infection/infection/releases/download/$INFECTION_VERSION/infection.phar"
    if [[ "$(sha256_of "$download")" != "$INFECTION_SHA256" ]]; then
        echo "The Infection $INFECTION_VERSION PHAR does not match the pinned SHA-256; not running it." >&2
        exit 1
    fi
    mv "$download" "$PHAR"
    trap - EXIT
fi

# --only-covering-test-cases runs, for each mutant, only the test methods that cover its line,
# not their whole test classes.
exec php "$PHAR" --git-diff-lines --git-diff-base="$BASE" --only-covering-test-cases "$@"
