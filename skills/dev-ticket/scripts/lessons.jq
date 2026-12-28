# Reads the sections "Lessons (v1)" of a text (markdown or Jira wiki markup) and checks them. Contract: ../references/lessons.md.
# Usage: jq -Rs --argjson terms '["<term of the local list>"]' -f lessons.jq < text
# Output: [{level, problems: [..], lessons: [{head, station, trigger, context, symptom, decision, evidence, problems: [..]}]}]
# A problem names the rule and never has the value: the output can go to a log.
def fields: ["context", "symptom", "decision", "evidence"];
def title: .[:1] as $c | ($c | ascii_upcase) + .[1:];
def unwiki: gsub("\\{\\{(?<c>(\\\\.|[^\\\\{}])*)\\}\\}"; "`\(.c)`") | gsub("\\\\(?<c>[{}\\[\\]])"; .c);
def leaks:
  [ (if test("(password|passwd|passphrase|(?<![a-z])pass|senha|secret|token|(api|private|access)[ _-]?key)[\"'`]*\\s*[:=]\\s*[\"'`]?\\S{4,}|://[^/\\s:@]+:[^/\\s@]+@|(bearer|basic)\\s+[a-z0-9+/._=-]{16,}|-----begin"; "i")
        or test("AKIA[0-9A-Z]{12,}|AIza[0-9A-Za-z_-]{20,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_\\w{20,}|glpat-[\\w-]{16,}|xox[a-z]-[\\w-]{10,}|(?<![A-Za-z])sk-[\\w-]{16,}|eyJ[\\w-]{10,}\\.") then "credential" else empty end),
    (if test("[A-Za-z0-9._+-]+@([A-Za-z0-9-]+\\.)+[A-Za-z]{2,}") then "e-mail" else empty end),
    (if test("(?<![0-9.])(10(\\.[0-9]{1,3}){3}|192\\.168(\\.[0-9]{1,3}){2}|172\\.(1[6-9]|2[0-9]|3[01])(\\.[0-9]{1,3}){2})(?![0-9])") then "private address" else empty end),
    (if test("/(home|Users)/[^/\\s]|[A-Za-z]:\\\\+Users\\\\") then "home path" else empty end),
    (if test("[0-9]{3}\\.[0-9]{3}\\.[0-9]{3}-[0-9]{2}|[0-9]{11,}") then "personal number" else empty end),
    ((ascii_downcase | gsub("\\s+"; " ")) as $v | if any($terms[] | ascii_downcase | gsub("\\s+"; " "); . as $t
        | gsub("(?<c>[^\\w\\s])"; "\\\(.c)") as $re
        | $v | test(if ($t | length) < 4 then "(^|[^\\p{L}\\p{N}])\($re)($|[^\\p{L}\\p{N}])" else $re end; "i")) then "local list" else empty end) ];
def verify:
  (.head | split("·") | map(gsub("^\\s+|\\s+$"; ""))) as $h
  | .station = ($h[0] // "") | .trigger = ($h[1] // "")
  | . as $l
  | .problems = .problems
      + (if .station | IN("spec", "plan", "implement", "self-review", "devcheck", "qa", "ship") then [] else ["unknown station"] end)
      + (if (.trigger | IN("stuck", "spec-changed", "sent-back", "escaped", "workaround")) and ($h | length) == 2 then [] else ["unknown trigger"] end)
      + (.head | leaks)
      + [ fields[] as $f | ($l[$f] // "") as $v
          | (if $v | test("^\\s*(<[^>]*>)?\\s*$") then "missing" elif ($v | length) > 300 then "more than 300 characters" else empty end, ($v | leaks[]))
          | "\($f | title): \(.)" ];

gsub("\r"; "") | split("\n")
| reduce .[] as $line ({code: false, open: false, wiki: false, sections: []};
    if $line | test("^\\s*(```|~~~|\\{noformat|\\{code)") then .code = (.code | not)
    elif .code then .
    elif $line | test("^(#{1,2}|h[12]\\.)\\s+\\**Lessons\\**(\\s*\\(v[0-9]+\\))?\\**\\s*([—–-].*)?$") then
      .open = true | .wiki = ($line | startswith("h"))
      | .sections += [{level: (if $line | test("^(#\\s|h1)") then 1 else 2 end), lessons: [],
          problems: (if $line | test("\\(v1\\)") then [] else ["unknown version: use (v1)"] end)}]
    elif .open and (.wiki as $w | $line | test(if $w then "^h[12]\\.\\s" else "^#{1,2}\\s" end)) then .open = false
    elif (.open | not) or ($line | test("^\\s*$")) then .
    else (if .wiki then $line | unwiki else $line end) as $text
      | ($text | capture("^\\s*[-*]+\\s+\\*{0,2}(?<f>Lesson|Context|Symptom|Decision|Evidence):\\*{0,2}\\s*(?<v>.*?)\\s*$") // null) as $m
      | if $m.f == "Lesson" then .sections[-1].lessons += [{head: $m.v, last: "head", problems: []}]
        elif .sections[-1].lessons == [] then .sections[-1].problems |= (. + ["text outside a lesson"] | unique)
        elif $m then ($m.f | ascii_downcase) as $f
          | .sections[-1].lessons[-1] |= (if has($f) then .problems += ["\($m.f): repeated"] else . end | .[$f] = $m.v | .last = $f)
        else .sections[-1].lessons[-1] |= (.last as $f | .[$f] += " " + ($text | gsub("^\\s+|\\s+$"; ""))) end
    end)
| .sections
| map(.lessons |= map(verify | del(.last))
    | if .lessons == [] then .problems += ["no lesson in the section"] else . end
    | if .level == 2 and (.lessons | length) > 3 then .problems += ["more than 3 lessons"] else . end)
