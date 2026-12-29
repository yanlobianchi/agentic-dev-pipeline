#!/usr/bin/env bash
# Self-check of scan-credentials.sh: a temporary git repo with each case (secret in the diff, only in the history,
# accepted form, .aiignore). Runs with the default awk and, when installed, with mawk (no {n} interval in regexes).
set -euo pipefail
SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/scan-credentials.sh"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
R="$T/repo"; mkdir -p "$R" "$T/mawk"
fail() { echo "FAIL[$AWKNAME]: $1"; echo "--- output:"; echo "$OUT"; exit 1; }
g() { git -C "$R" "$@"; }

g init -q -b main
g config user.email t@t && g config user.name t
g config color.ui always && g config diff.noprefix true
echo base > "$R/README" && g add -A && g commit -qm base
g checkout -qb feature/PROJ-1

mkdir -p "$R/config" "$R/secrets" "$R/src" "$R/front"
echo 'password: s3cr3t\dReal' > "$R/config/application.yml"
echo 'password: ${DB_PASSWORD}' > "$R/config/prod.yml"
echo 'password: ${DB_PASSWORD:s3cr3t}' > "$R/config/fallback.yml"
echo 'token=abcdef123456' > "$R/secrets/key.txt"
echo 'token=abc123secret' > "$R/front/.env"
printf 'secrets/\n/build\n.env\n' > "$R/.aiignore"
echo 'def url = "jdbc:postgresql://app:s3cr3t@db:5432/x"' > "$R/src/Conn.groovy"
echo "def smtpPass = 'Real#2026'" > "$R/src/Mail.groovy"
echo 'passphrase: abc123' > "$R/config/key.yml"
echo 'def k = "AKIAABCDEFGHIJKLMNOP"' > "$R/src/Aws.groovy"
echo '++ senha=abc123' > "$R/notes.txt"
echo 'api_key=abc123xyz789' > "$R/old.properties"
printf 'Step 3: the test passes.\nThe secretary signs the passage.\n' > "$R/src/Doc.md"
echo 'db.pass=s3cr3tReal' > "$R/config/db.properties"
g add -A && g commit -qm "feat: PROJ-1 cases"
HIST="$(g rev-parse --short HEAD)"
g rm -q old.properties && g commit -qm "fix: PROJ-1 remove"

suite() {
  AWKNAME="$1"
  OUT="$(cd "$R" && bash "$SCRIPT" HEAD)" || fail "exit != 0 with no candidate"
  [ -z "$OUT" ] || fail "listed a candidate with no case"

  set +e; OUT="$(cd "$R" && bash "$SCRIPT" main)"; RC=$?; set -e
  [ "$RC" = 1 ] || fail "exit $RC with candidates (expected 1)"
  grep -q '^diff config/application.yml:1:' <<<"$OUT" || fail "missed the secret in the diff"
  ! grep -q '^hist .* config/application.yml' <<<"$OUT" || fail "repeated in hist what is in the diff"
  grep -q "^hist $HIST old.properties:1:" <<<"$OUT" || fail "missed the secret only in the history"
  ! grep -q '^diff old.properties' <<<"$OUT" || fail "listed a removed file in the diff"
  ! grep -q 'prod.yml' <<<"$OUT" || fail "listed \${VAR} with no fallback"
  grep -q '^diff config/fallback.yml:1:' <<<"$OUT" || fail "missed \${VAR:fallback}"
  grep -q '^restricted secrets/key.txt$' <<<"$OUT" || fail "did not list the restricted file by name"
  grep -q '^restricted front/.env$' <<<"$OUT" || fail ".env from .aiignore does not match in a subfolder"
  ! grep -q 'abcdef123456\|abc123secret' <<<"$OUT" || fail "printed content of an .aiignore file"
  grep -q '^diff src/Conn.groovy:1:' <<<"$OUT" || fail "missed user:password in a URL"
  grep -q '^diff src/Mail.groovy:1:' <<<"$OUT" || fail "missed smtpPass"
  grep -q '^diff config/key.yml:1:' <<<"$OUT" || fail "missed passphrase"
  grep -q '^diff src/Aws.groovy:1:' <<<"$OUT" || fail "missed the AKIA key"
  grep -q '^diff notes.txt:1:' <<<"$OUT" || fail "an added line starting with '++' was read as a header"
  ! grep -q 'Doc.md' <<<"$OUT" || fail "listed plain words (passes, secretary, passage)"
  grep -q '^diff config/db.properties:1:' <<<"$OUT" || fail "missed the pass= key"

  ROOT_OUT="$OUT"; set +e; OUT="$(cd "$R/front" && bash "$SCRIPT" main)"; RC=$?; set -e
  [ "$RC" = 1 ] && [ "$OUT" = "$ROOT_OUT" ] || fail "a subfolder does not give the output of the root"

  set +e; (cd "$R" && bash "$SCRIPT") >/dev/null 2>&1; RC=$?; set -e
  [ "$RC" = 2 ] || fail "no <base> should exit 2, got $RC"
  set +e; (cd "$R" && bash "$SCRIPT" origin/does-not-exist) >/dev/null 2>&1; RC=$?; set -e
  [ "$RC" = 2 ] || fail "unknown base should exit 2, got $RC"
}

suite awk
if command -v mawk >/dev/null; then
  ln -s "$(command -v mawk)" "$T/mawk/awk"
  PATH="$T/mawk:$PATH" suite mawk
fi
echo "ok: scan-credentials.sh"
