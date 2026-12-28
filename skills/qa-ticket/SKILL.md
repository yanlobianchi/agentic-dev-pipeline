---
name: qa-ticket
description: >
  Use when a ticket (PROJ-123, #9) in Ready for QA or QA needs its QA, for
  any team — "QA this ticket", "check the DevReport checklist" —
  including building test data, testing the screen, or choosing between
  local, database, API and the QA environment.
---

# Ticket QA

`<skills>` is the folder that contains this skill's folder: in a command,
replace it with the absolute path.

**REQUIRED SUB-SKILL:** `qa-core`. It gives the flow: gate, test script,
deployed version, test data, execution, verdict and publishing. This skill
finds the profile of the ticket's team and says what holds for every team.
The profile says how to test in that team's product.

## Input

The ticket key, `PROJECT-NUMBER`, in capitals. For a GitHub issue (`#9`,
`owner/repo#9` or its link), also follow "GitHub issue" of `qa-core`. With no
ticket in one of these forms, ask for it and stop. An optional `lean` after
the key asks for a lean retest (`qa-core`, step 2.3).

## Profile

Before "Before testing" of `qa-core`, run
`bash <skills>/qa-ticket/scripts/profile.sh <id> --repo <clone>`, as in
"Profile" of `git-conventions` (with no clone, leave `--repo` out).

| Output | Do |
|---|---|
| `file=<path>` and the fields (exit 0) | read the whole file and follow it |
| exit 1, or no `file=` (no team profile) | manual: go on with only this skill and `qa-core`, and the report says "no profile for <project>". Automatic: stop with that reason, without writing to the ticket |
| `qa=off` in every repository of the ticket | say that the project has no QA and stop |
| `ERROR` (exit 3) | say the reason and stop |

Profiles live in `QA_PROFILES_DIR` (default `profiles/` next to this skill;
start from `profiles/example.md`). The profile completes `qa-core` in these
sections:

| Profile section | `qa-core` step |
|---|---|
| Environments (URLs, context, namespaces) | 3 and 5 |
| Deployed version (tag rules, how to deploy) | 3 |
| Test data | 4 and cleanup (7.1) |
| How to validate, External dependencies, Login and screen | 5 |
| Common mistakes | all |
| Alternative environment (only with `alternative`) | 3 and 5 |
| Modules by QA type (optional) | read only the module of the QA type, decided in step 2 |

Frontmatter fields: `profile` (name), `projects` (project keys and
GitHub `owner/repo`, space separated), `login` (`automatic` or `manual`),
`environment`, `alternative` (an alternative QA environment; empty when there
is none), `slots` and `chat-space`. The last two are for the automatic queue;
`slots: 0` keeps the profile out of it. The branch fields, `qa` and the
section `## Domain rules` are in "Profile" of `git-conventions`.

## Never

- Open a URL outside the `environment`, the `alternative` and the local
  environment (`localhost`). A production URL is never opened, not even from a
  link on the screen. The `block-production-hosts.py` hook (see the README)
  enforces this for `playwright-cli` and browser MCP calls.
- Trigger an operation in the customer's systems (`qa-core` rule). The
  profile's "External dependencies" section lists those operations, the label
  rule, and what to do when the script depends on one of them.
- Fill in the login screen when the profile has `login: manual`: the person
  logs in (section "Login").
- Copy personal data of end users (name, national id, member number, birth
  date) into the report or the chat.

## Environment and deployed version

- Choose the application from the DevReport (`Environment` and `Services`
  lines), from the ticket's repository, or from the screen of the script, with
  the profile's "Environments" section. A ticket that touches more than one
  application is tested in each.
- Version `OUT` that the sync of `qa-core` step 3 does not fix: in the manual
  mode question, the options are "Deploy the version and test", "Stop (QA
  inconclusive)" and, when the profile has `alternative`, "Test in
  <alternative>". The deploy tool comes from the profile's "Deployed version"
  section; with none, `qa-core` step 3 holds.
- Profile with `qa-branch`: in `qa-core` step 3, put `QA_BRANCH=<qa-branch>`
  before `bash …/deployed-version.sh`.
- Alternative environment: only with the person's yes, in the cases of the
  profile's "Alternative environment" section.

## Login

- `login: automatic`: follow the profile's "Login and screen" section.
- `login: manual` in automatic mode: nobody logs in. Stop with the reason
  "manual login in the profile", without writing to the ticket.
- `login: manual` in manual mode: the person logs in once in a
  `playwright-cli` window; the skill saves the session and goes on headless.
  1. `cd <scratchpad>` (`playwright-cli` writes its `.playwright-cli/` folder
     where it opens) and
     `playwright-cli -s=qa-<SLUG> open --headed <application URL>`.
  2. Say in one line: "Log in in the window I opened (<URL>); I go on alone
     when the application opens."
  3. Wait in the background (an `until` loop over
     `playwright-cli -s=qa-<SLUG> eval "location.href"`) until the URL
     leaves the profile's login screens and is on the application path. After
     10 minutes, ask whether the person will log in now or stops.
  4. `playwright-cli -s=qa-<SLUG> state-save <scratchpad>/qa-<SLUG>/session.json`
     and `playwright-cli -s=qa-<SLUG> close`.
  5. To test, open the headless session as in `qa-core` ("Screen and
     screenshots"), `state-load <scratchpad>/qa-<SLUG>/session.json` and
     `goto <URL>`. If the session expires, repeat from step 1.

## Screen

- Before leaving a screen with a changed form, run
  `eval "window.onbeforeunload = null; window.addEventListener('beforeunload', e => e.stopImmediatePropagation(), true)"`.
  The second command silences the warnings registered through
  `addEventListener`. If the "Leave site?" dialog still shows, use
  `dialog-dismiss` and go on in a new tab.
- An item with no screen (job, flow, robot, migration, event consumer): test
  it through the observable effect. Examples: the run or rerun of the flow and
  its events, the migration run screen, the grid or the file it produces.

## Test data

- Test data comes from the DevReport (`Test data` line) and the comments that
  add to it. Before asking, look for the data through another screen of the
  same application and through the tools of the profile's "Test data" section.
- Ask only what comes from outside your product or decides the environment, in
  one question, with the recommendation as the first option. With no answer,
  follow `qa-core` step 4.
- A file the script says to import (spreadsheet, XML): ask the person for the
  local path. In automatic mode, with no file, it is missing test data
  (`qa-core` step 4).
- A robot or third-party integration flow (a partner portal, a supplier site)
  can act on a real external system, even in QA. Before triggering it, ask, in
  the same question as the test data. The mock the profile names is not a real
  external system.

## New team

Copy `profiles/example.md` to `<QA_PROFILES_DIR>/<team>.md`, fill in the
frontmatter (fields of section "Profile") and the sections of the table. Extra
files of the profile (a module with scripts) go in
`<QA_PROFILES_DIR>/<team>/`. The skill does not change.
