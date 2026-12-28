---
name: qa-core
description: Use when a ticket QA skill (`qa-ticket`, with the team profile) says to follow `qa-core`, or when automatic QA (a chat agent, a CI queue) is about to test a Jira ticket in Ready for QA.
---

# QA core

`<skills>` is the folder that contains this skill's folder: in a command,
replace it with the absolute path.

The flow and rules for every ticket QA, from the gate to publishing, also with
no person (in a pod with QA access). The product profile says **how** to test
in that product: login, test data, mocks, screens and what never to touch in
the customer's systems. The scripts live in `<skills>/qa-core/scripts/` and
run with no LLM; call each one with `bash`. Settings come from
`~/.config/agentic-dev-pipeline/pipeline.env`.

## Modes

| Mode | How it starts | Ticket writes |
|---|---|---|
| Manual (default) | a person calls the QA skill | before a send-back and before publishing, show the comment and ask; taking the QA does not ask |
| Automatic | the request has `--auto` (chat agent, CI queue) | comments and moves without asking |
| Dry run | `DRY_RUN=1` in the environment the agent starts in (the shell or the pod env), never call by call | no script writes; each write becomes a `[dry-run]` line on stderr (use `2>&1`), and the report stays in a file |

Jira credential: `JIRA_EMAIL` and `JIRA_API_TOKEN` in the environment or in
`~/.config/jira/credentials.env`, plus `JIRA_BASE`. A token with no
attachment scope: `JIRA_ATTACH_EMAIL`, `JIRA_ATTACH_TOKEN` and
`JIRA_ATTACH_BASE` give another credential only for attachments (and JQL). With
no credential, the scripts stop without writing and say what is missing: in
manual mode, ask the person; in automatic mode, stop with the reason.

## Automatic mode

Nobody answers questions. Where this skill or the profile says to ask:

- Follow the skill's recommendation, when there is one.
- With no recommendation, or when the action is in the "Only locally, or with
  an OK" column of "Changing the service in QA": do not do it. Record in the
  report what was missing. The TC that depends on it is INCONCLUSIVE.
- "Show before writing" becomes a record: the report says what you wrote,
  where, and how you undid it.
- The gate runs with `--auto` (step 1).

## Rules

- Production is read-only. The QA environment is shared: create the minimum,
  marked `qa-<SLUG>`, and undo it at the end.
- Nothing that writes into the customer's systems (ERP, third-party portals,
  FTP, RPA) nor into a real third party. The profile says what those are; a
  step that depends on them becomes "validate in production".
- The expected result comes from the test script and the acceptance criteria,
  never from what the screen shows. A failure only becomes a rejection after
  it is reproduced a second time, from scratch.
- Every item validated on screen has a screenshot. A screenshot with personal
  data has the region covered before publishing.
- Never type a password nor print a token.
- Never drive a person's own browser (e.g. a Chrome extension MCP): it is
  logged in to production. Use a headless `playwright-cli` session.
- A ticket leaves Ready for QA always through QA: Ready for QA → QA → target.
  The scripts do both moves.

## Tools

| For | Use |
|---|---|
| Domain state (batch, execution, queue, record) | the product's QA MCP or API, when the profile names one |
| Reading and seeding the QA database | `psql "$PG_QA"` (password in `~/.pgpass`) |
| The shape of a scenario in production, never the data | a read-only production database access (`SELECT` only) |
| Pod, log, image, replicas | `kubectl` with `KUBE_CONTEXT` |
| Deploying the latest QA tag | the CD system (step 3) |
| Config keys (mock, flag, URL) | the profile's config store tool |
| Events | the message broker console or CLI |
| Logs and traces | the observability tool (an MCP or its API) |
| Image build and time | the CI tool |
| JWT and a browser session with no person | the profile's login recipe |
| Screen | `playwright-cli` |

With no MCP (in a pod, for example), use the next form that proves the same:
the database through `psql` instead of a domain MCP, `kubectl logs` instead
of the observability tool.

## Before testing

`bash <skills>/qa-core/scripts/preflight.sh` prints `OK <item>`,
`MISSING <item>: <reason>` or `SKIP <item>: <reason>` per tool and access.
Exit 1: an essential item is missing (`jq`, `curl`, Jira credential, the QA
environment); say why and stop. `MISSING` with exit 0: go on, and the TC that
depends on the item is "not validated", with the reason.

## GitHub issue

The scripts `gate.sh`, `send-back.sh` and `publish-report.sh` are for Jira.
A GitHub issue has only manual QA. Automatic mode: stop with the reason
"automatic QA is only for Jira", without writing. Manual mode follows the
steps below with these changes (`<tracker>` is
`bash <skills>/dev-ticket/scripts/tracker.sh`; contract in
`<skills>/dev-ticket/references/tracker.md`):

| Step | Instead of the Jira script |
|---|---|
| Preflight | a `MISSING` Jira credential does not stop the QA |
| Gate | `<tracker> read <ref>`: the `stage` is `ready-for-qa` or `qa`. Write the last trusted comment with `kind: devreport` to a file and run `bash <skills>/devcheck/scripts/check-devreport-qa.sh < <file>`. Exit 1 → the send-back below, with the `missing:` lines |
| Take | `<tracker> status <id> qa` |
| Send-back | `<tracker> comment <id> <file>`, then `<tracker> status <id> ready-for-dev` |
| Publish | the report in markdown, with `<tracker> comment`. Then `status`: APPROVED → `ready-for-release`, REJECTED → `ready-for-dev`, INCONCLUSIVE → no change. The API cannot attach a file: the screenshots stay in the local folder, and the report says so |

## 1. Gate

`bash <skills>/qa-core/scripts/gate.sh <KEY>` prints one line. In automatic
mode, add `--auto`: the gate only accepts Ready for QA and stops when the QA
field holds another person or an open ticket blocks this one.

| Output | Do |
|---|---|
| `GO` | take the QA and go to step 2 |
| `STOP <reason>` | say the reason and stop, without writing to Jira. `STOP qa-not-needed` in manual mode: say the reason and ask whether the person wants to go on. `STOP local-only` in manual mode: if the person wants, go on with the profile's local QA |
| `SEND_BACK <gaps>` | `bash <skills>/qa-core/scripts/send-back.sh <KEY> devreport "<gaps>"` and stop. The gaps are the text after `SEND_BACK`, as printed |
| `LOCAL_ONLY <reason>` | `bash <skills>/qa-core/scripts/send-back.sh <KEY> local-only "<reason>"`. Automatic: stop. Manual: if the person wants, go on with the profile's local QA |
| `ERROR <reason>` (exit 3) | Jira or the DevReport checker failed: say why and stop, without writing. Never treat it as `SEND_BACK` |

Taking the QA:
`bash -c '. <skills>/qa-core/scripts/jira.sh && jira_take_qa <KEY> [accountId]'`.
It moves the ticket to QA and, when `JIRA_QA_FIELD` is set, puts the person in
it. In manual mode, the `accountId` is the requester's (`atlassianUserInfo`);
in automatic mode, the one the request brings. With none, the Jira credential
owner.

`send-back.sh` exits 1 when there is no path to Ready for Dev (nothing
written) and 3 when Jira fails. With 3, the message says what was written.
"Nothing was written": run it again. Otherwise do not run it again, because
the comment would be posted twice: say why and what is left to do by hand, and
stop.

## 2. Test script

1. The source is the latest DevReport: the `## QA` section with its TCs,
   `Services`, `Environment`, `User` and `Test data`.
2. Comments after it add to it when they change or add steps: an automated
   reviewer's QA script, developer guidance, the devcheck report. From each
   source only the latest version counts. A TC written before a fix may be
   stale: rewrite it from the latest fix and note that.
   **Merging scripts.** With an automatic script (reviewer QA script,
   DevReport, description) and a human script (a comment by a person on the
   ticket that says how to test — developer, analyst, product owner, another
   QA, any title or format; bots do not count), merge both into an optimized
   QA, with the human points first:
   - Every human scenario, step and expected result goes in whole, in its
     order and with its test data, and goes first, so it is the last to suffer
     from a budget or usage limit.
   - The automatic script complements it: steps and regression the human does
     not cover go after; the automatic regression runs whole, added to the
     human one.
   - Same action and same expected result in both become one TC, with the
     fuller test data and the human expected result. Automatic TCs of the same
     scenario, screen and data join into one sequence, to spend fewer
     screenshots and steps.
   - A conflict of expected result, data or order: the human one wins, and the
     divergence goes in the report. If the automatic script says it does not
     simulate a step and the human asks for it, try the human's, respecting
     the product's guards. Between two humans, the latest comment wins and the
     other becomes a note.
   - Mark the origin of each TC (`developer`, `analyst`, `reviewer`,
     `devreport`, `description` or `both`) in the record and in the report,
     with who wrote each source and what was merged. With only one kind of
     script, follow it as it comes.
3. Retest: the ticket already came back from a rejected QA if there is an
   earlier `QA REJECTED` comment or a QA → Ready for Dev transition in the
   changelog (either is enough; with no comment, the failed TCs come from what
   the developer wrote when sending it back). The order is fixed and wins over
   the merge:
   1. the TCs that failed, with the previous QA's test data (steps, values and
      screenshots from the comment; data not written there, rebuild it from
      the comment and the DevReport and say in the report it was rebuilt);
   2. the developer's "How to retest", or the human script written after the
      send-back;
   3. the rest of the merge (latest automatic script and other points),
      without repeating what 1 and 2 cover;
   4. the regression, adding the old script's (which serves only for that)
      and the new one.
   A script written before the send-back does not create a new TC, because the
   fix may have changed what held. The report says it is a retest and names
   the original rejection (date and TC).
   **Lean retest** (only when the person asks, with `lean` after the key; the
   default is always the full retest): only items 1 and 2 run, and the
   regression is limited to the flow and screens the fix touched, plus the
   latest script's "What must not have changed". The other TCs are "not run
   (lean retest)" in the report, one by one, and do not affect the verdict: no
   failure is APPROVED, with the caveat of what was left out; the comment
   says the retest was lean. On a ticket that did not come back from QA,
   `lean` is ignored and QA is full. Automatic mode has no lean retest.
4. List the acceptance criteria of the description and link each one to a TC.
   A criterion with no TC gets one. A TC with no explicit expected result:
   derive it from the acceptance criterion and mark it "inferred expected
   result".
5. Write criteria and TCs in the QA record,
   `<scratchpad>/qa-<SLUG>/qa-<SLUG>.md`. The report comes from it.

## 3. Deployed version

For each service of the `Services` line:
`bash <skills>/qa-core/scripts/deployed-version.sh <context> <namespace> <deployment> <clone> <merge commit or ticket branch>`.
The context and namespace come from the profile. Also check the pod is
`Running`, with no recent restart.

| Output | Do |
|---|---|
| `DEPLOYED` | go on |
| `OUT` | do not test: a REJECTED would be false. See below how to deploy the version |
| `NOT_CHECKED` | go on and record in the report that the version was not checked |

With `OUT`, deploy the version when you can: if the CD system shows the app
out of sync and its target already has the commit, sync it, without asking,
in both modes. Then run the script again. Otherwise, in manual mode, say what
is missing and ask; in automatic mode, give INCONCLUSIVE (step 6), with the
reason.

A mutable tag (`<branch>-SNAPSHOT`): `DEPLOYED` only says the branch tip has
the commit. Also check the pod started after the merge.

**A `-SNAPSHOT` dependency** (a library with no QA tag): the image tag does
not prove which build of the jar went in. Compare the image build time (CI
tool) with the snapshot publish time. If they do not match, list the jar in
the pod (`kubectl exec … -- ls -l <lib folder> | grep <lib>`; a `kubectl exec`:
see "Changing the service in QA"). Without that, the report says the library
version was not checked.

## 4. Test data

1. If the ticket fixes a data scenario (status, configuration, a third party,
   volume), find its shape in production, read-only. Bring the shape, never
   the data. A change to generic code only (library, retry, refactor): skip it
   and say you skipped it.
2. The starting point is the `Test data` and `User` lines and the `Given:` of
   each TC. Check whether the data already exists in QA before creating it.
3. Build it through the profile. Note the created ids in the record.
4. Manual: before writing to QA, show what you will insert or change
   (config keys included) and where. Automatic: record it in the report.
5. Before asking or sending back, look for the data through another screen,
   the database or the profile's tool. If you cannot (a scenario QA does not
   have, a failing recipe, a script that does not say the data):
   `bash <skills>/qa-core/scripts/send-back.sh <KEY> test-data "<what was missing>"`
   and stop.

## 5. Execution

For each TC, use the lightest form that proves the behavior. The TC's How in
the DevReport is the starting point. If the database or the API prove the
item, do not run the flow on screen.

| Form | Enough when |
|---|---|
| Domain MCP | batch, execution or queue state the product's QA MCP shows |
| Database | stored state the MCP does not show (outbox, configuration, migration, count); trigger it through the API or a job and check with SQL |
| API | an endpoint contract or response, with no screen rule |
| Screen | a visible change, a screen flow, a message, a permission, or the script says "on screen" |

Environment of each TC:

- **Local** when the database or only the backends prove the item. Also when
  the scenario is destructive for a shared environment: taking a service
  down, injecting a failure, exhausting retries.
  - Dependency failure: `docker stop` and `start` of the container (down) or
    Toxiproxy (slow, timeout).
  - Long behavior (retries, backoff, windows): shrink the local config. Record
    the value used and that the real value did not run.
- **QA** for the rest and for the regression.
- Manual: if a TC can run locally, show the table TC → form → environment →
  data and ask, with your recommendation. Automatic: QA; a TC that only runs
  locally is INCONCLUSIVE, with the reason.
- If no central TC runs in QA (the ticket can only be tested on the developer
  machine):
  `bash <skills>/qa-core/scripts/send-back.sh <KEY> local-only "<reason>"`.
  The label takes the ticket out of the automatic queue. Automatic: stop.
  Manual: if the person wants, go on with local QA.

During execution:

- Record each command, the real output, the name of each screenshot and the
  status of each TC in the record right away. After `/compact` or in a new
  session, read the record again and continue from the missing TCs, without
  redoing the done ones.
- A TC with numbers (totals, differences, counts): record
  `field: expected x actual`, read as text, besides the screenshot.
- Looking up a route, a screen, parameters or a test value in the code: a
  read-only search subagent with a small model, a closed question, the
  repository and the branch; it returns up to 10 lines. The main session does
  not sweep code (dozens of greps can push the context past 150k tokens).
- Always run the regression of the main flow touched (TC-R), even when the
  script does not list it.
- A slow asynchronous item (job, backoff, query): trigger it, go on with the
  other TCs and follow it in the background (an `until` loop over the state
  query), never with a long foreground `sleep`.
- A failure injected into a shared queue or task (an invalid outbox event, a
  queue item, a stuck batch): the component serves every tenant in QA. Inject
  only into a test tenant and run a legitimate control event or batch with it,
  both followed in the background. If the legitimate one stops, remove what
  you injected and check for duplicates before going on: it is a QA finding.
  In SQL with `now()`, set the business time zone first
  (`SET TIME ZONE '<zone>'`).
- An event: find in the code who publishes it (on which action or status,
  through an outbox or directly), who consumes it and its shape. That says
  when to read the topic and how to filter. Publishing a test event follows
  "Changing the service in QA".

### Screen and screenshots

- Read and check the screen as text (`snapshot`, `eval`), never by
  screenshot. Wait for a condition, not for time. On failure, read `console`
  and `network` and keep the error line.
- Always a headless session:
  `playwright-cli -s=qa-<SLUG> open --config <scratchpad>/pw-hires.json`,
  with the file
  `{"browser":{"launchOptions":{"headless":true},"contextOptions":{"viewport":{"width":1600,"height":900},"deviceScaleFactor":2}}}`.
  The login comes from the profile. At the end,
  `playwright-cli -s=qa-<SLUG> close`.
- A screenshot at the moment that proves the item (message, final state,
  changed data), and one before the action when the before matters:
  `playwright-cli -s=qa-<SLUG> screenshot <ref> --hires --filename=<scratchpad>/qa-<SLUG>/shots/qa-<SLUG>-NN-<what-it-proves>.png`.
  The `<ref>` is the element that proves it (modal, grid, cited rows), with no
  side menu or empty area; with no `<ref>`, the whole screen. An absence step
  (a button or menu that does not show) also shows the user or role. Cite the
  name in the record right away.
- **Clean, readable screenshots:** the `<ref>` never cuts a panel, column or
  text at the edge: check the rightmost column ends whole, and use the
  ancestor that holds the whole grid, without the side menu. In a filter or
  search field, scroll the text to the start (`eval` with
  `el.scrollLeft = 0`) and blur it (`document.activeElement.blur()`); if the
  value still does not fit, it goes whole in the report caption. Text must be
  readable in Jira (a comment at 100% width, about 900 px): crop a dense grid
  to the grid only, with the cited rows, and text smaller than about 11 px in
  the PNG gets a second screenshot of just that region.
- **A screenshot that proves a number:** a TC that states a total, a count or
  "N are missing" shows the proof on screen: a pagination footer with the
  total, a filter that isolates the failing rows, or the row highlighted
  (`eval` with `el.style.outline = '3px solid red'`, on screen only, writing
  no data). When only a script proves it (reading the whole grid), attach the
  script output as text in the report and say in the caption that the
  screenshot is a sample.
- **A paginated list:** show 25 or 50 rows and scroll to the row that proves
  the item. A panel or dialog: open it before the screenshot.
- **A snackbar or toast:** disappears in about 2 s. Take the screenshot 1 to
  1.5 s after the click. If the screenshot misses the message and the network
  shows the response, repeat the action. Conclude "the message does not
  appear" only with a `MutationObserver` or a DOM poll.
- **Personal data:** a screen with personal data returns to the context
  filtered: read the element with `eval`, replacing national id numbers,
  document numbers and long digit runs (card or member numbers) with `***`,
  instead of the `snapshot` of the whole page. In the screenshot, cover the
  region before publishing (Python with Pillow, a filled
  `ImageDraw.rectangle`; without Pillow,
  `convert <shot> -fill black -draw 'rectangle x1,y1 x2,y2' <shot>`). With
  neither, the screenshot does not go into the report, and the TC says why.
- **No `playwright-cli`:** in manual mode, help the person install it. Without
  it, a screen TC is INCONCLUSIVE.

## Changing the service in QA

QA is shared: what you change, every team sees.

| Allowed, in both modes | Only locally, or with the person's OK in manual mode |
|---|---|
| Triggering a flow, job or endpoint through the API | Taking down or restarting a service; changing replicas, a configmap or the network |
| A config key of a test tenant, with the previous value noted and restored | A config key that applies to every tenant |
| An event or queue item in a test tenant, with the step 5 control | Publishing an event to the broker |
| A CD sync to the latest QA tag (step 3) | `kubectl exec` in the pod |
| Test data in the QA database, marked `qa-<SLUG>` | Writing to another tenant's data |

## 6. Verdict

- **APPROVED:** every TC QA can simulate passed. "Validate in production"
  becomes a caveat.
- **REJECTED:** a TC failed twice, with evidence. A failure against an
  "inferred expected result" only rejects after it is checked on the ticket
  or in the code.
- **INCONCLUSIVE:** nothing failed, but a TC did not run (environment, version
  out, a pending decision).

## 7. Cleanup, report and publishing

1. Undo the test data and keys you changed, through the profile. Check it.
2. Write the QA Report in Jira wiki markup at
   `<scratchpad>/qa-<SLUG>/report.wiki`, with the template below and the
   `ste-writing` skill. Screenshots go in `<scratchpad>/qa-<SLUG>/shots/`,
   named `qa-<SLUG>-NN-<what-it-proves>.png`, each cited as `!name.png!`
   alone in its paragraph, with an empty line before and after, followed by an
   italic caption that says what to look at (no `|thumbnail`, which becomes a
   200 px card). A trigger of
   `<skills>/dev-ticket/references/lessons.md` → the lesson goes in the
   report.
3. Manual: show the report and ask "Publish and move", "Adjust the report" or
   "Do not touch the ticket". Automatic: publish.
4. `bash <skills>/qa-core/scripts/publish-report.sh <KEY> <report.wiki> <shots folder> <APPROVED|REJECTED|INCONCLUSIVE>`.
   It attaches the screenshots, comments, fixes the image widths and moves:
   approved → Ready for Release; rejected → Ready for Dev; inconclusive stays
   in QA. Exits: 1, nothing written (an image that is not `.png`, a missing
   screenshot, no path to the target or unreadable Jira); 3, Jira failed, and
   the message says what was written. "Nothing was written": run it again.
   Otherwise do not run it again, because the attachments and the report would
   be posted twice: finish by hand what is missing.

In the evidence, show the result and describe the query in words (table,
filter). Jira's security filter may reject with 403 a comment holding a full
SQL query or command.

## QA Report template

```
h1. QA <APPROVED|REJECTED|INCONCLUSIVE>
*Tested by:* <name> · *Date:* <YYYY-MM-DD> · *Environment:* <qa | local> · <service>:<tag> · *Test data:* <what was used; created and removed>

h2. Business result
* <what now works or works again>
* <what was preserved>
* Regression: <main flow ran with no errors>

h2. Acceptance criteria
||Criterion or risk||Origin||Status||Covered by||
|<ticket criterion>|criterion|(/) Approved|TC1|
|<devcheck finding that asked for its own TC>|devcheck|(/) Mitigated|TC2|
|Regression: <main flow>|regression|(/) Approved|TC-R|

h2. Product behavior after this ticket
* *Given* <context>, *when* <action>, *then* <result>

h2. Test cases
h3. TC1: <description> (/)
*Test data:* <ids, batches, records>
*What it validates:* AC1: <criterion>
*Result:* <what happened>
*Evidence:* <query described in words + real result cut to the lines that prove it>

!qa-<SLUG>-01-<what-it-proves>.png!

_<what to look at in the screenshot>_

h2. Failures
<per TC: step by step, expected × actual, evidence; or "none">

h2. Not validated in QA
<item, reason, what covers it; or "nothing">
```

## Common mistakes

| Mistake | Fix |
|---|---|
| Testing without running the gate | Step 1: the ticket may be out of Ready for QA or lack the QA section. |
| Treating a gate `ERROR` as `SEND_BACK` | Stop: the ticket may be right, and the comment would go out empty. |
| Testing without checking the deployed version | Step 3: `OUT` gives a false REJECTED. |
| Assuming the tag has the right `-SNAPSHOT` library | Step 3: compare the image build with the snapshot. |
| Doing everything on screen | The database or the API are enough for stored state. |
| Deciding alone, in manual mode, that a TC runs locally | The choice is the person's: ask, with a recommendation. |
| Taking down or changing a shared service to simulate a failure | Do it locally ("Changing the service in QA"). |
| Copying production data into QA | Production only gives the scenario's shape. |
| Waiting for a job with `sleep` | An `until` loop over the state query, in the background. |
| Following a TC from a DevReport the fix changed | Step 2.2: the newest comment wins. |
| Rejecting on the first failure | Reproduce it from scratch first. |
| Forgetting the cleanup | Step 7.1, before the report. |
| Publishing with a cited screenshot missing | `publish-report.sh` stops before writing; take the screenshot or remove the citation. |
