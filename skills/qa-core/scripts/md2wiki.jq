# Markdown to Jira wiki markup (API v2), for the text the stations write: headings, bold, code, lists, quotes, tables, links.
# Usage: jq -Rsr -f md2wiki.jq < file.md
# shortcut: italics and nested quotes stay as they are; add them when a station writes them.
def token: "`[^`]+`|!?\\[[^\\]]*\\]\\([^)\\s]+\\)|\\*\\*.+?\\*\\*|\\\\[^\\w\\s]|[{\\[]";
def inline:
  (match(token) // null) as $m
  | if $m == null then .
    else .[:$m.offset] + ($m.string
        | if length == 1 then "\\" + .
          elif startswith("`") then "{{" + (.[1:-1] | gsub("(?<c>[{}])"; "\\" + .c)) + "}}"
          elif startswith("**") then "*" + (.[2:-2] | inline) + "*"
          elif startswith("\\") then .
          else capture("\\[(?<t>[^\\]]*)\\]\\((?<u>[^)]+)\\)") | "[\(.t | gsub("[|{}]"; " "))|\(.u)]" end)
      + (.[$m.offset + $m.length:] | inline) end;
def separator: test("^\\s*\\|[\\s:|-]*-[\\s:|-]*$");
def line:
  if test("^#{1,6}\\s") then capture("^(?<h>#+)\\s+(?<t>.*)") | "h\(.h | length). \(.t | inline)"
  elif test("^\\s*([-*+]|\\d+[.)])\\s") then
    capture("^(?<i>\\s*)(?<b>[-*+]|\\d+[.)])\\s+(?<t>.*)") | (if .b | test("\\d") then "#" else "*" end) * ((.i | length) / 2 + 1 | floor) + " " + (.t | inline)
  elif test("^>\\s?") then "bq. " + (sub("^>\\s?"; "") | inline)
  elif test("^\\s*(-{3,}|\\*{3,})\\s*$") then "----"
  else inline end;
gsub("\r"; "") | split("\n") as $l
| reduce range($l | length) as $i ({out: [], code: false};
    if $l[$i] | test("^\\s*```") then .code = (.code | not) | .out += ["{noformat}"]
    elif .code then .out += [$l[$i]]
    elif ($l[$i] | separator) and $i > 0 and ($l[$i - 1] | test("^\\s*\\|")) then .
    elif ($l[$i + 1] // "" | separator) and ($l[$i] | test("^\\s*\\|")) then .out += [$l[$i] | inline | gsub("(?<!\\\\)\\|"; "||")]
    else .out += [$l[$i] | line] end)
| .out | join("\n")
