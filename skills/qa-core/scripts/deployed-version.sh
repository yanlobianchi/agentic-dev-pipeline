#!/usr/bin/env bash
# Deployed version: is the ticket's commit in the image running in the cluster? Only reads.
# Usage: bash deployed-version.sh <kubectl context, or - inside a pod> <namespace> <deployment> <repo clone> <ticket commit or branch>
# The image tag tells the base, in this order:
#   1. a git tag with the same name;
#   2. a rule from IMAGE_TAG_RULES (pipeline.env): space-separated "<glob>=<branch>" pairs, e.g. '*-qa.*=qa *-rc.*=release';
#      with no rules and QA_BRANCH set, the default is "*-$QA_BRANCH.*=$QA_BRANCH";
#   3. "<branch>-SNAPSHOT" → <branch>;
#   4. a commit hash (7 to 40 hex digits, optionally "sha-" first) → that commit.
# With no fetch (a pod with no git access), a commit outside the local refs gives NOT_CHECKED, never OUT.
# Output: DEPLOYED <image> (0) | OUT <image> <reason> (1) | NOT_CHECKED <reason> (3)
set -uo pipefail
ctx=${1:?} ns=${2:?} dep=${3:?} clone=${4:?} commit=${5:?}
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
_cfg="${PIPELINE_CONFIG:-$HOME/.config/agentic-dev-pipeline/pipeline.env}"
# The environment wins over the file: a project can have its own QA branch
_branch="${QA_BRANCH:-}" _rules="${IMAGE_TAG_RULES:-}"
# shellcheck disable=SC1090
[ -f "$_cfg" ] && . "$_cfg"
QA_BRANCH="${_branch:-${QA_BRANCH:-}}" IMAGE_TAG_RULES="${_rules:-${IMAGE_TAG_RULES:-}}"
. "$DIR/kube.sh"
kube_args "$ctx"
rules="$IMAGE_TAG_RULES"
[ -n "$rules" ] || [ -z "$QA_BRANCH" ] || rules="*-$QA_BRANCH.*=$QA_BRANCH"

image=$(kubectl "${KUBE_ARGS[@]}" -n "$ns" get deploy "$dep" -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null) &&
  [ -n "$image" ] || { echo "NOT_CHECKED kubectl: no image for $ns/$dep in $ctx"; exit 3; }
git -C "$clone" rev-parse --git-dir >/dev/null 2>&1 || { echo "NOT_CHECKED clone: $clone is not a git repository"; exit 3; }
fetched=1; git -C "$clone" fetch -q --tags origin 2>/dev/null || fetched=0

tag=${image##*:} base=
if git -C "$clone" rev-parse -q --verify "refs/tags/$tag^{commit}" >/dev/null; then base="refs/tags/$tag"; fi
if [ -z "$base" ]; then
  for r in $rules; do
    # shellcheck disable=SC2053
    [[ "$tag" == ${r%%=*} ]] && { base="origin/${r#*=}"; break; }
  done
fi
[ -n "$base" ] || [[ "$tag" != *-SNAPSHOT ]] || base="origin/${tag%-SNAPSHOT}"
if [ -z "$base" ] && [[ "${tag#sha-}" =~ ^[0-9a-f]{7,40}$ ]]; then
  base=$(git -C "$clone" rev-parse -q --verify "${tag#sha-}^{commit}") || { echo "NOT_CHECKED tag $tag: commit not in the clone"; exit 3; }
fi
[ -n "$base" ] || { echo "NOT_CHECKED tag $tag: no rule says which branch it comes from (IMAGE_TAG_RULES)"; exit 3; }
git -C "$clone" rev-parse -q --verify "$base^{commit}" >/dev/null || { echo "NOT_CHECKED base $base does not exist in the clone"; exit 3; }

want=$(git -C "$clone" rev-parse -q --verify "$commit^{commit}" || git -C "$clone" rev-parse -q --verify "origin/$commit^{commit}") ||
  { echo "NOT_CHECKED commit $commit does not exist in the clone"; exit 3; }
git -C "$clone" merge-base --is-ancestor "$want" "$base" && { echo "DEPLOYED $image"; exit 0; }
[ "$fetched" = 1 ] || { echo "NOT_CHECKED fetch failed: commit ${want:0:12} is not in the local $base, which may be stale"; exit 3; }
echo "OUT $image: commit ${want:0:12} is not in $base"; exit 1
