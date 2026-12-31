#!/usr/bin/env bash
# The text that stays in English ("Language" in ste-writing) agrees with what the scripts and the skills read. No network.
# It takes the templates from the skills, writes the content in other alphabets, and gives the reports to the real scripts:
# a label that changes in only one side fails here.
# shellcheck disable=SC2016
set -uo pipefail
S="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)/skills"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }
is() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: '$2', not '$3'"; fi; }
. "$(dirname "$S")/test/fake-home.sh"
export HOME="$T" PIPELINE_CONFIG=/dev/null JIRA_EMAIL=me@example.com JIRA_API_TOKEN=t JIRA_BASE=https://jira.example
unset LESSONS_DENYLIST GITHUB_STATUS_LABELS GH_REPO JIRA_QA_FIELD DRY_RUN

# block <file> <heading>: the first code block after that line
block() { awk -v h="$2" 'index($0, h) == 1 {f = 1} f && /^```$/ && p {exit} p {print} f && /^```/ {p = 1}' "$1"; }
block "$S/self-review/SKILL.md" '### DevReport comment template' > "$T/main"   # the part that each DevReport has, also with no manual QA
{ cat "$T/main"; block "$S/self-review/references/manual-qa.md" '## Template'; } > "$T/devreport"
block "$S/qa-core/SKILL.md" '## QA Report template' > "$T/qa-report"
block "$S/dev-ticket/references/lessons.md" '## Format' > "$T/lessons"
block "$S/spec-ticket/references/improvement.md" '# Spec template' > "$T/spec"
block "$S/spec-ticket/references/bug.md" '# Spec template' > "$T/bug"
block "$S/plan-ticket/SKILL.md" '## Template' > "$T/plan"
block "$S/spec-ticket/references/decision.md" '## 4. ADR' > "$T/adr"
block "$S/team-ticket/SKILL.md" '## 2. ' > "$T/brief.sh"
for f in devreport qa-report lessons spec bug plan adr brief.sh; do [ -s "$T/$f" ] || bad "no template: $f"; done

# ---- AC1: one place
rule=$(awk '/^## / {p = /^## Language$/} p' "$S/ste-writing/SKILL.md")
is "the rule is in one file" "$(grep -rlE 'Fixed text\*\*|the one that the person (asks|writes)' "$S" "$S/../AGENTS.md" | sort | tr '\n' ' ')" "$S/ste-writing/SKILL.md "
for f in ../AGENTS.md dev-ticket/SKILL.md dev-ticket/references/lessons.md plan-ticket/SKILL.md qa-core/SKILL.md; do
  if tr '\n' ' ' < "$S/$f" | grep -qE 'anguage[^.]*`ste-writing`'; then ok "$f points to the rule"; else bad "$f does not point to the rule"; fi
done

# ---- AC2: each text that is read is in the template that has to have it, or in the rule
echo "$rule" > "$T/rule"
templates_of() { # templates_of <label with its value>: where a label that the text cites in `code` has to be. A new label needs a line here
  case $1 in
    BLOCKED:* | Workaround:* | "Contract answer:"*) echo rule ;;
    "Human review: yes"*) echo spec bug ;;   # the line of the spec; the one of the DevReport has "needed"
    "Human review:"* | "Manual QA:"*) echo main devreport ;;
    Environment:* | Given:* | Expected:*) echo devreport ;;
    Supersedes:*) echo adr ;;
    *) echo none ;;
  esac
}
# reads: each text that a script or a skill looks for, as "<who>|<text>|<templates>"
reads() {
  local l h
  grep -vE '^(#|$)' "$S/self-review/references/devreport-qa.fields" | sed 's/.*/check-devreport-qa.sh|&:|devreport/'
  # The labels that a regular expression of a script has, such as "Manual QA:"
  cat "$S"/{qa-core/scripts/gate.sh,devcheck/scripts/check-devreport-qa.sh} | grep -vE '^ *#' | grep -oE '\]\*[A-Z][A-Za-z]+ [A-Za-z]+:' | cut -c3- | sort -u | sed 's/.*/a script|&|devreport/'
  # The labels that a skill or a reference cites in `code`, such as `Human review: needed`. Two are rows of an ADR that only a person reads
  while IFS= read -r l; do echo "a skill|${l%%:*}:|$(templates_of "$l")"; done < <(grep -rhoE '`[*]*[A-Z][A-Za-z]+( [A-Za-z]+)*:[*]*[^`]*`' "$S" --include='*.md' |
    tr -d '`*' | grep -vE '^(No difference|Decision):' | sort -u) | sort -u
  for h in $(grep -oE '\([A-Z][A-Za-z| ]+\)' "$T/brief.sh" | tr -d '()' | tr ' ' '_' | tr '|' ' '); do
    case $h in Root* | Fix | Reg*) l=bug ;; Limits) l='spec bug' ;; *) l=spec ;; esac; echo "team-ticket|## ${h//_/ }|$l"; done
}
# lost <folder>: each text that is not in one of its templates
lost() {
  local who text where w
  while IFS='|' read -r who text where; do
    for w in $where; do tr -d '*' < "$1/$w" 2> /dev/null | grep -qF -- "$text" || echo "$who reads '$text', and it is not in: $w"; done
  done < "$T/reads"
}
reads > "$T/reads"
n=$(wc -l < "$T/reads"); if [ "$n" -ge 20 ]; then ok "$n texts to look for"; else bad "only $n texts to look for: $(cat "$T/reads")"; fi
out=$(lost "$T"); if [ -z "$out" ]; then ok "each text that is read is in its template"; else bad "$out"; fi
# A label that changes in only one template is found, also when another template has the same label
while IFS='|' read -r f l; do
  rm -rf "${T:?}/mutant"; mkdir "$T/mutant"; cp "$T"/{main,devreport,spec,bug,adr,rule} "$T/mutant"; sed -i "s/$l:/Renamed:/" "$T/mutant/$f"
  if [ "$(lost "$T/mutant" | grep -cF "'$l:', and it is not in: $f")" -ge 1 ]; then ok "caught: '$l:' renamed only in $f"; else bad "not caught: '$l:' renamed only in $f"; fi
done <<< $'main|Human review\nmain|Manual QA\ndevreport|Human review\ndevreport|Manual QA\ndevreport|Environment\nspec|Human review\nbug|Human review\nadr|Supersedes\nrule|BLOCKED'
# The examples of the rule are real: each one is in a template
while IFS= read -r x; do
  if grep -qF -- "$x" "$T"/{devreport,qa-report,lessons,spec,plan}; then ok "the example '$x' of the rule is in a template"; else bad "the rule cites '$x', but no template has it"; fi
done < <(sed -n '/^- each/,/^- the marks/p' <<<"$rule" | grep -v '^- the marks' | grep -oE '`[^`]+`' | tr -d '`' | grep -vx ':')

# ---- AC3: the content in other alphabets
# fill <template> <text>: the text in the place of each <...>. With options, the first one, and the text after its dash
cat > "$T/fill.py" <<'P'
import re, sys
src, text, pick = open(sys.argv[1], encoding="utf-8").read(), sys.argv[2], sys.argv[3:]
out, depth, buf = "", 0, ""
def value(b):
    options = [o.split(" — ") for o in re.split(r" *\| *", b)]
    head = next((o[0] for o in options if o[0] in pick), options[0][0])
    fixed = len(options) > 1 and re.fullmatch(r"(not )?needed|yes|no|none|qa|local|[A-Z]+", head)
    return (head + (" — " + text if any(len(o) > 1 for o in options) else "")) if fixed else text
for c in src:
    if c == "<": depth += 1; buf += c if depth > 1 else ""
    elif c == ">" and depth: depth -= 1; out += value(buf) if not depth else ""; buf = buf + c if depth else ""
    elif depth: buf += c
    else: out += c
sys.stdout.buffer.write(out.encode("utf-8"))
P
fill() { local f=$1; shift; python3 "$T/fill.py" "$T/$f" "$@"; }
# headings <template> <text>: the template of a spec has a hint after each heading: the text goes in its place
headings() { sed -E 's/^(## [A-Za-z ]*[a-z]) +—.*/\1/; s/^ {10,}.*//' "$T/$1" | awk -v x="$2" '{print} /^## / {print x}' | sed "s/<KEY>/$3/; s/<title>/$2/; s/<link>/$2/"; }

mkdir "$T/bin"; cp "$S/dev-ticket/scripts/fake-gh.py" "$T/bin/gh"; cp "$S/qa-core/scripts/fake-curl.sh" "$T/bin/curl"; chmod +x "$T/bin/"*
printf '\x89PNG\r\n\x1a\n\0\0\0\rIHDR\0\0\6\x40\0\0\3\x84' > "$T/shot.png"
wiki() { jq -Rsr -f "$S/qa-core/scripts/md2wiki.jq"; }
all() { # all <language> <text> <one letter>: every script that reads a report. One line for each difference
  local W="$T/$1-$LC_ALL-$AWK"; mkdir -p "$W/bin" "$W/shots"; ln -s "$(command -v "$AWK")" "$W/bin/awk"
  export PATH="$W/bin:$T/bin:$PATH" CALLS="$W/calls" TICKET_JSON="$W/ticket.json" GH_STATE="$W/gh.json" GH_CALLS="$W/gh.calls"
  same() { [ "$2" = "$3" ] || echo "$1: '$2', not '$3'"; }
  gate() { jq -n --rawfile d "$1" '{fields: {status: {name: "Ready for QA"}, labels: [], issuelinks: [], comment: {comments: [{body: $d}]}}}' > "$TICKET_JSON"; bash "$S/qa-core/scripts/gate.sh" X-1; }
  local dr="$W/dr.md" x
  fill devreport "$2" > "$dr"; wiki < "$dr" > "$W/dr.wiki"
  for x in "$dr" "$W/dr.wiki"; do same "check-devreport-qa ${x##*.}" "$(bash "$S/devcheck/scripts/check-devreport-qa.sh" < "$x" 2>&1; echo $?)" 0; done
  same "gate" "$(gate "$W/dr.wiki")" GO
  fill devreport "$2" no | wiki > "$W/x"; same "gate, Automated QA: no" "$(gate "$W/x")" "LOCAL_ONLY $2"
  fill devreport "$2" 'not needed' | wiki > "$W/x"; same "gate, Manual QA: not needed" "$(gate "$W/x" | cut -d: -f1)" "STOP qa-not-needed"

  { echo '## Lessons (v1)'; grep -E '^ *- \*\*' "$T/lessons" | sed -E "s/^(  - \*\*[A-Za-z]+:\*\*) .*/\1 $2/"; } > "$W/lessons.md"; wiki < "$W/lessons.md" > "$W/lessons.wiki"
  for x in md wiki; do same "lessons $x" "$(bash "$S/dev-ticket/scripts/lessons.sh" list < "$W/lessons.$x" 2>&1 | jq -r '.trigger + .symptom')" "escaped$2"; done
  sed -E "s/^(  - \*\*Context:\*\*) .*/\1 $(printf "$3%.0s" {1..300})/" "$W/lessons.md" > "$W/x"
  same "lessons, 300 characters" "$(bash "$S/dev-ticket/scripts/lessons.sh" check "$W/x" 2> /dev/null; echo $?)" 0

  { fill qa-report "$2" APPROVED | sed 's/^!.*!$/!shot.png!/'; cat "$W/lessons.wiki"; } > "$W/report.wiki"; cp "$T/shot.png" "$W/shots/"
  same "QA report: its heading" "$(head -1 "$W/report.wiki")" "h1. QA APPROVED"
  same "QA report: lessons" "$(bash "$S/dev-ticket/scripts/lessons.sh" check "$W/report.wiki" 2> /dev/null; echo $?)" 0
  jq '.fields.status.name = "QA"' "$TICKET_JSON" > "$W/x" && cp "$W/x" "$TICKET_JSON"; : > "$CALLS"
  bash "$S/qa-core/scripts/publish-report.sh" X-1 "$W/report.wiki" "$W/shots" APPROVED > /dev/null 2>&1
  same "publish-report" "$? $(sed -n 's/^POST .*\/comment //p' "$CALLS" | jq -j .body | cmp - "$W/report.wiki" && jq -r .fields.status.name "$TICKET_JSON")" "0 Ready for Release"

  headings spec "$2" '#9' > "$W/spec.md"
  jq -n --rawfile s "$W/spec.md" --rawfile d "$dr" '{me: "dev", assoc: "OWNER", cwd: "a/b", pulls: {}, issues: {"a/b#9": {number: 9, title: "T", body: "", state: "open", html_url: "u", labels: [], assignees: []}},
    comments: [$s, $d, "text"] | to_entries | map({id: .key, body: .value, user: {login: "dev"}, author_association: "OWNER", created_at: "", updated_at: ""})}' > "$GH_STATE"
  same "tracker read" "$(bash "$S/dev-ticket/scripts/tracker.sh" read '#9' | jq -r '[.comments[].kind] | join(",")')" "spec,devreport,"
  same "tracker comment --spec" "$(bash "$S/dev-ticket/scripts/tracker.sh" comment '#9' "$W/spec.md" --spec)" "edited comment 0 on a/b#9"

  for x in spec bug; do
    headings "$x" "$2" '#9' > "$W/s.md"; { fill plan "$2" | sed 's/^## Plan.*/## Plan — #9/'; printf '\n#### T5 — %s\n' "$2"; } > "$W/p.md"
    local cmd; cmd=$(cat "$T/brief.sh"); cmd=${cmd//<spec>/$W/s.md}; cmd=${cmd//<plan>/$W/p.md}; cmd=${cmd//<KEY>/#9}; cmd=${cmd//<temp>\/<SLUG>-<repository>.md/$W/brief}; bash -c "${cmd//T(2|4)/T(1)}"
    same "team-ticket brief of a $x" "$(grep -oE '^##+ [A-Z][A-Za-z0-9]*' "$W/brief" | tr -d '# ' | paste -sd ' ' -)" "$([ $x = bug ] && echo 'Root Fix Regression Limits T1' || echo 'Acceptance Design Limits T1')"
  done
}
while IFS='|' read -r l text letter; do
  for LC_ALL in C C.UTF-8; do for AWK in awk mawk; do
    command -v "$AWK" > /dev/null || continue
    (export LC_ALL AWK; all "$l" "$text" "$letter") > "$T/out-$l-$LC_ALL-$AWK" 2>&1 &
  done; done
done < <(printf '%s\n' "Portuguese|a exportação não respeita o filtro da tela|ç" "Japanese|「出力」は画面の条件に従わない。確認：一致|界" "Arabic|لا يحترم التصدير عوامل التصفية؛ تحقق منه|ع")
wait
n=0
for f in "$T"/out-*; do n=$((n + 1)); if [ -s "$f" ]; then bad "${f##*/out-}"; sed 's/^/       /' "$f" | head -20; else ok "each script reads the reports: ${f##*/out-}"; fi; done
[ "$n" -ge 6 ] || bad "only $n combinations ran"

[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
