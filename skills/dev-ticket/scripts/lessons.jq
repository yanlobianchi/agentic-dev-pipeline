# Reads the sections "Lessons (v1)" of a text (markdown or Jira wiki markup) and checks them. Contract: ../references/lessons.md.
# Usage: jq -Rs --argjson terms '["<term of the local list>"]' -f lessons.jq < text
# Output: [{level, problems: [..], lessons: [{head, station, trigger, context, symptom, decision, evidence, problems: [..]}]}]
# With a list of texts in $scan[0] (a slurped file): checks any text, and gives only the names of the rules. null: the sections, as above.
# A problem names the rule and never has the value: the output can go to a log.
def fields: ["context", "symptom", "decision", "evidence"];
def title: .[:1] as $c | ($c | ascii_upcase) + .[1:];
def unwiki: gsub("\\{\\{(?<c>(\\\\.|[^\\\\{}])*)\\}\\}"; "`\(.c)`") | gsub("\\\\(?<c>[{}\\[\\]])"; .c);
def words: gsub("[^\\p{L}\\p{N}]+"; " ") | ascii_downcase;   # "Acme-Health" and "**Acme** Health" are the same name
# Formatted Brazilian numbers: a CNPJ (digits, or the alphanumeric form) and a phone. An area code has no zero. A range of years is not a phone.
def cnpj: test("(?<![A-Za-z0-9])[A-Z0-9]{2}\\.[A-Z0-9]{3}\\.[A-Z0-9]{3}/[A-Z0-9]{4}-[0-9]{2}(?![0-9])");
def phone:
  gsub("(?<![0-9])(19|20)[0-9]{2}[ -](19|20)[0-9]{2}(?![0-9])"; "")
  | test("(?<![\\w.-])(\\(0?[1-9][1-9]\\) ?(9[ .]?)?[0-9]{4}[ .-]?[0-9]{4}|0?[1-9][1-9][ .-]9[ .]?[0-9]{4}[ .-][0-9]{4}|0?[1-9][1-9] [2-5][0-9]{3}-[0-9]{4}|9[0-9]{4}-[0-9]{4})(?![\\w-]|\\.[0-9])")
    or test("(?<![\\w.])\\+55[ .-]?\\(?[1-9][1-9]\\)?[ .-]?9?[ .]?[0-9]{4}[ .-]?[0-9]{4}(?![0-9])");
def leaks:
  # Forms that have no secret and no person: ${VAR}, the clone address, the user of a CI runner, a run number, a UUID, a date and hour
  (gsub("\\$\\{[A-Za-z0-9_.]+\\}|(?<![\\w.+-])git@|/(home)/runner(?=/)|(?<!\\w)PWD=/\\S*|/(runs|job)/[0-9]+|(?<!\\w)[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}(?!\\w)"; "")
    | gsub("(?<![0-9])20[0-9]{2}(0[1-9]|1[0-2])[0-3][0-9]([0-9]{4}|[0-9]{6})(?![0-9])"; "")) as $t
  | [ (if $t | test("(password|passwd|passphrase|(?<![a-z])(pass|pwd)|senha|secret|token|credential|(api|private|access|account|client)[ _-]?key)[\"'`*]*\\s*[:=][\"'`*]*\\s*[\"'`]?\\S{4,}|://[^/\\s:@]+:[^/\\s@]+@|(\\s-u\\s*|--user[ =])[^\\s:]+:(?![0-9]+(\\s|$))\\S|bearer\\s+[a-z0-9+/._=-]{20,}|basic\\s+(?=\\S*[0-9=])[a-z0-9+/._=-]{16,}|-----begin"; "i")
        or test("AKIA[0-9A-Z]{12,}|AIza[0-9A-Za-z_-]{20,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_\\w{20,}|glpat-[\\w-]{16,}|xox[a-z]-[\\w-]{10,}|(?<![A-Za-z])sk-[\\w-]{16,}|eyJ[\\w-]{10,}\\.") then "credential" else empty end),
    (if $t | test("[A-Za-z0-9._+-]+@([A-Za-z0-9-]+\\.)+[A-Za-z]{2,}") then "e-mail" else empty end),
    (if test("(?<![0-9.])(10(\\.[0-9]{1,3}){3}|192\\.168(\\.[0-9]{1,3}){2}|172\\.(1[6-9]|2[0-9]|3[01])(\\.[0-9]{1,3}){2})(?![0-9])") then "private address" else empty end),
    (if $t | test("/(home|Users)/[^/\\s]|[A-Za-z]:\\\\+Users\\\\") then "home path" else empty end),
    (if $t | test("[0-9]{3}\\.[0-9]{3}\\.[0-9]{3}-[0-9]{2}|[0-9]{11,}") or ($t | cnpj or phone) then "personal number" else empty end),
    (ascii_downcase as $raw | " \(words) " as $v | if any($terms[]; ascii_downcase as $x | (words | gsub("^ | $"; "")) as $n
        | if ($n | length) < 2 then $raw | contains($x) else ($n | gsub(" "; "")) as $one   # a name with no space, as in a class. Japanese, Chinese and Thai have no spaces, and Korean joins a particle: a short name is not a whole word there
          | ($v | test(if ($n | length) < 4 and ($n | test("[\\p{Han}\\p{Hiragana}\\p{Katakana}\\p{Thai}\\p{Hangul}]") | not) then " \($n) " else $n end; "i")) or (($one | length) > 5 and ($v | contains($one))) end) then "local list" else empty end) ];
# scan: gsub is slow in a long text, so the lessons go line by line. The text: each line alone, and the whole text for what can break in two lines: a name, or 6 words in sequence of a lesson
def scan:
  (words | split(" ") | map(select(. != ""))) as $w | ([$scan[0][] | " \(split("\n") | map(words | split(" ")[] | select(. != "")) | join(" ")) "]) as $lessons
  | [ (split("\n")[] | leaks[]), (leaks[] | select(. == "local list")),
      (if any(range(($w | length) - 5); " \($w[.:. + 6] | join(" ")) " as $six | any($lessons[]; contains($six))) then "text of a lesson" else empty end) ] | unique;
def verify:
  (.head | split("·") | map(gsub("^\\s+|\\s+$"; ""))) as $h
  | .station = ($h[0] // "") | .trigger = ($h[1] // "")
  | . as $l
  | .problems = .problems
      + (if .station | IN("spec", "plan", "implement", "self-review", "devcheck", "qa", "ship") then [] else ["unknown station"] end)
      + (if (.trigger | IN("stuck", "spec-changed", "sent-back", "escaped", "workaround")) and ($h | length) == 2 then [] else ["unknown trigger"] end)
      + (.head | leaks)
      + [ fields[] as $f | ($l[$f] // "") as $v
          | (if $v | test("^\\W*$|^[`*]*<[^>]*>[`*]*$|^(todo|tbd|n/?a)\\W*$"; "i") then "missing" elif ($v | length) > 300 then "more than 300 characters" else empty end, ($v | leaks[]))
          | "\($f | title): \(.)" ];

# code(<open block or null>): the block that is open after this line. A block closes with its own mark: a fence with the same
# character and the same length or more, a wiki block with the same tag. A tag in backticks or after a backslash is text.
def code($open):
  (capture("^\\s*(?<m>`{3,}|~{3,})(?<rest>.*)$") // null) as $f
  | if $open != null and ($open | test("^[`~]")) then
      if $f != null and ($f.m | startswith($open)) and ($f.rest | test("^\\s*$")) then null else $open end
    elif $open == null and $f != null and (($f.m | startswith("~")) or ($f.rest | contains("`") | not)) then $f.m
    else reduce (gsub("`[^`]*`"; "") | [match("(?<!\\\\)\\{(noformat|code)(:[^}]*)?\\}"; "g").captures[0].string][]) as $tag ($open;
      if . == null then $tag elif . == $tag then null else . end) end;

gsub("\r"; "") | if $scan[0] then scan else split("\n")
| reduce .[] as $line ({code: null, hidden: false, open: false, wiki: false, blank: false, sections: []};
    .code as $was | .code = ($line | code($was))
    | if .code != $was or .code then
        .hidden = (.code != null and (.hidden or ($line | test("^(##?|h[12]\\.)\\s+Lessons \\(v"))))
    elif $line | test("^(#+|h[1-6]\\.)\\s+(\\**lessons\\**\\s*[:.]?\\s*$|.*\\blessons\\**\\s*\\(v[0-9]+\\))"; "i") then
      .open = true | .blank = false | .wiki = ($line | startswith("h"))
      | .sections += [{level: (if $line | test("^(#|h1\\.)\\s") then 1 else 2 end), lessons: [],
          problems: (if $line | test("^(##?|h[12]\\.)\\s+Lessons \\(v1\\)\\s*(— .*)?$") then []
                     elif $line | test("\\(v1\\)") then ["another form of the heading: use ## Lessons (v1)"] else ["unknown version: use (v1)"] end)}]
    elif .open and (.wiki as $w | $line | test(if $w then "^h[12]\\.\\s" else "^#{1,2}\\s" end)) then .open = false
    elif .open | not then .
    elif $line | test("^\\s*$") then .blank = true
    else (if .wiki then $line | unwiki else $line end) as $text
      | ($text | capture("^\\s*[-*]+\\s+\\*{0,2}(?<f>Lesson|Context|Symptom|Decision|Evidence):\\*{0,2}\\s*(?<v>.*?)\\s*$") // null) as $m
      | .blank as $blank | .blank = false
      | if $m.f == "Lesson" then .sections[-1].lessons += [{head: $m.v, last: "head", problems: []}]
        elif .sections[-1].lessons == [] or ($m == null and ($blank or ($text | test("^\\s*(#+\\s|h[1-6]\\.|\\||-{3,}|\\{|[-*]+\\s)")))) then
          .sections[-1].problems |= (. + ["text outside a lesson"] | unique)
        elif $m then ($m.f | ascii_downcase) as $f
          | .sections[-1].lessons[-1] |= (if has($f) then .problems += ["\($m.f): repeated"] else . end | .[$f] = $m.v | .last = $f)
        else .sections[-1].lessons[-1] |= (.last as $f | .[$f] += " " + ($text | gsub("^\\s+|\\s+$"; ""))) end
    end)
| .sections + (if .hidden then [{level: 2, lessons: [], problems: ["a code block before the section does not close"]}] else [] end)
| map(.lessons |= map(verify | del(.last))
    | if .lessons == [] and .problems == [] then .problems += ["no lesson in the section"] else . end
    | if .level == 2 and (.lessons | length) > 3 then .problems += ["more than 3 lessons"] else . end) end
