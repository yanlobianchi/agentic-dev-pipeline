#!/usr/bin/env bash
# Test of deployed-version.sh, no network: a fake kubectl and a temporary git repository.
# Usage: bash skills/qa-core/scripts/deployed-version.test.sh   → OK or FAIL (n)
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
mkdir -p "$T/bin"
cat > "$T/bin/kubectl" <<'FAKE'
#!/usr/bin/env bash
[ -n "${IMAGE:-}" ] || { echo "Error from server (NotFound)" >&2; exit 1; }
echo -n "$IMAGE"
FAKE
chmod +x "$T/bin/kubectl"
export PATH="$T/bin:$PATH" KUBECONFIG=/dev/null PIPELINE_CONFIG=/dev/null QA_BRANCH=qa IMAGE_TAG_RULES=
failures=0
ok() { echo "ok - $1"; }
bad() { echo "FAIL - $1"; failures=$((failures + 1)); }

# remote with A (tag 1.0.0) → B (qa) → C (release); the clone has all three
g() { git -c user.email=t@e -c user.name=t "$@" >/dev/null 2>&1; }
g init --bare "$T/remote.git"
g clone "$T/remote.git" "$T/w"
cd "$T/w" && g commit --allow-empty -m A && A=$(git rev-parse HEAD) && g tag 1.0.0 && g commit --allow-empty -m B && B=$(git rev-parse HEAD) &&
  g push origin HEAD:refs/heads/main HEAD:refs/heads/qa 1.0.0 && g commit --allow-empty -m C && C=$(git rev-parse HEAD) &&
  g push origin HEAD:refs/heads/release && cd - >/dev/null
g clone "$T/remote.git" "$T/clone"
v() { IMAGE="$1" bash "$DIR/deployed-version.sh" qa billing app "$2" "$3" 2>/dev/null; }

out=$(v reg/app:1.0.0 "$T/clone" "$A"); rc=$?
[ "$rc" = 0 ] && [[ "$out" == "DEPLOYED reg/app:1.0.0" ]] && ok "commit inside the tag: DEPLOYED" || bad "tag with the commit (rc=$rc): $out"
out=$(v reg/app:1.0.0 "$T/clone" "$B"); rc=$?
[ "$rc" = 1 ] && [[ "$out" == "OUT reg/app:1.0.0"* ]] && ok "commit after the tag: OUT" || bad "tag without the commit (rc=$rc): $out"
out=$(v reg/app:2.0.0-qa.3 "$T/clone" "$B"); rc=$?
[ "$rc" = 0 ] && [[ "$out" == DEPLOYED* ]] && ok "tag -qa. with QA_BRANCH=qa: checked against the qa branch" || bad "qa branch (rc=$rc): $out"
out=$(v reg/app:release-SNAPSHOT "$T/clone" "$C"); rc=$?
[ "$rc" = 0 ] && [[ "$out" == DEPLOYED* ]] && ok "tag release-SNAPSHOT: the remote release branch" || bad "SNAPSHOT (rc=$rc): $out"
out=$(IMAGE_TAG_RULES='*-rc.*=release' v reg/app:5.1.0-rc.7 "$T/clone" "$C"); rc=$?
[ "$rc" = 0 ] && [[ "$out" == DEPLOYED* ]] && ok "IMAGE_TAG_RULES: -rc. checked against release" || bad "rule (rc=$rc): $out"
# the environment wins over pipeline.env: a project whose QA branch is not the one of the machine
printf 'QA_BRANCH=other\nIMAGE_TAG_RULES=\n' > "$T/branch.env"
out=$(PIPELINE_CONFIG="$T/branch.env" v reg/app:2.0.0-qa.3 "$T/clone" "$B"); rc=$?
[ "$rc" = 0 ] && [[ "$out" == DEPLOYED* ]] && ok "QA_BRANCH of the environment wins over pipeline.env" || bad "QA_BRANCH precedence (rc=$rc): $out"
printf 'IMAGE_TAG_RULES="*-rc.*=qa"\n' > "$T/rules.env"
out=$(PIPELINE_CONFIG="$T/rules.env" IMAGE_TAG_RULES='*-rc.*=release' v reg/app:5.1.0-rc.7 "$T/clone" "$C"); rc=$?
[ "$rc" = 0 ] && [[ "$out" == DEPLOYED* ]] && ok "IMAGE_TAG_RULES of the environment wins over pipeline.env" || bad "rules precedence (rc=$rc): $out"
printf 'QA_BRANCH=qa\n' > "$T/file.env"
out=$(PIPELINE_CONFIG="$T/file.env" QA_BRANCH= v reg/app:2.0.0-qa.3 "$T/clone" "$B"); rc=$?
[ "$rc" = 0 ] && [[ "$out" == DEPLOYED* ]] && ok "with no QA_BRANCH in the environment, pipeline.env holds" || bad "QA_BRANCH of the file (rc=$rc): $out"
out=$(v "reg/app:sha-${B:0:7}" "$T/clone" "$A"); rc=$?
[ "$rc" = 0 ] && [[ "$out" == DEPLOYED* ]] && ok "tag with a commit hash: the ancestor is deployed" || bad "sha tag (rc=$rc): $out"
out=$(v "reg/app:${A:0:9}" "$T/clone" "$B"); rc=$?
[ "$rc" = 1 ] && [[ "$out" == OUT* ]] && ok "tag with an older commit hash: OUT" || bad "old sha tag (rc=$rc): $out"
# a failed fetch (a pod with no git access): a commit outside the local refs is not OUT, because they may be stale
g clone "$T/remote.git" "$T/clone2" && cd "$T/clone2" && g commit --allow-empty -m D && D=$(git rev-parse HEAD) && g remote set-url origin "$T/no-access.git" && cd - >/dev/null
out=$(v reg/app:2.0.0-qa.3 "$T/clone2" "$D"); rc=$?
[ "$rc" = 3 ] && [[ "$out" == "NOT_CHECKED fetch"* ]] && ok "failed fetch and the commit is not in the local refs: NOT_CHECKED" || bad "failed fetch (rc=$rc): $out"
out=$(v reg/app:2.0.0-qa.3 "$T/clone2" "$B"); rc=$?
[ "$rc" = 0 ] && [[ "$out" == DEPLOYED* ]] && ok "failed fetch, but the commit is already in the local refs: DEPLOYED" || bad "failed fetch with the commit (rc=$rc): $out"
out=$(v reg/app:latest "$T/clone" "$A"); rc=$?
[ "$rc" = 3 ] && [[ "$out" == NOT_CHECKED* ]] && ok "tag with no known branch: NOT_CHECKED" || bad "unknown tag (rc=$rc): $out"
out=$(v "" "$T/clone" "$A"); rc=$?
[ "$rc" = 3 ] && [[ "$out" == "NOT_CHECKED kubectl"* ]] && ok "kubectl failed: NOT_CHECKED" || bad "kubectl (rc=$rc): $out"
out=$(v reg/app:1.0.0 "$T/does-not-exist" "$A"); rc=$?
[ "$rc" = 3 ] && [[ "$out" == "NOT_CHECKED clone"* ]] && ok "no clone: NOT_CHECKED" || bad "no clone (rc=$rc): $out"
out=$(v reg/app:1.0.0 "$T/clone" deadbeef); rc=$?
[ "$rc" = 3 ] && [[ "$out" == "NOT_CHECKED commit"* ]] && ok "unknown commit: NOT_CHECKED" || bad "commit (rc=$rc): $out"

# context "-": the kubeconfig of the environment (a pod in the cluster), no --context
cat > "$T/bin/kubectl" <<'FAKE'
#!/usr/bin/env bash
case " $* " in *" --context "*) echo "should not pass --context: $*" >&2; exit 1 ;; esac
echo -n "$IMAGE"
FAKE
out=$(IMAGE=reg/app:1.0.0 bash "$DIR/deployed-version.sh" - billing app "$T/clone" "$A" 2>&1); rc=$?
[ "$rc" = 0 ] && [[ "$out" == DEPLOYED* ]] && ok "context -: no --context" || bad "context - (rc=$rc): $out"

[ "$failures" = 0 ] && echo "ok: deployed-version.sh" || { echo "FAIL ($failures)"; exit 1; }
