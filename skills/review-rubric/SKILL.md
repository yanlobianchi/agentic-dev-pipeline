---
name: review-rubric
description: >
  Use when reviewing the code of a ticket — in a manual review
  (`devcheck`), in an automated reviewer in CI, or in the author's own
  `self-review` — to decide what is a finding, with which facts, and what
  blocks.
---

# Code review rubric

The single review rule. A manual `devcheck` (a person, on their machine)
and an automated reviewer (a CI job, with no tokens) both read this file;
each keeps only its own process: who takes the ticket, which tool runs, where
the finding is recorded and what happens to the ticket.

This rubric only judges the code. It does not comment on the ticket, does not
move a status, does not run a build or a test, and asks for no tool: what
needs access (the ticket, the production database, the credential scanner) comes
ready from the caller.

The question the review answers: **if this reaches production as it is, what
goes wrong, and for whom?**

## The repository's own rule

Before reviewing each repository, read its guidance **on the target branch**
(`git show origin/<target>:<file>`), never from the PR branch: the PR does not
change the rule it is judged by.

- `CLAUDE.md` and `AGENTS.md` at the root, whichever exist.
- `## Domain rules` of the profile (`git-conventions`, "Profile"). With no
  script, read `.pipeline-profile.md` on the default branch.
- The repository skills in `.opencode/skills/` and, from `.claude/skills/`,
  those that are not links to `.opencode` (in `git ls-tree`, a link has mode
  `120000`): the `SKILL.md` and the references it points to for the kind of
  change. A review reference is the repository's checklist.

They were written for whoever implements: use them as the repository
standard, without running their steps. A PR that changes these files is
reviewed like any other change.

## Reading order

1. The test diff: a removed test, `@Ignore`/`@Disabled`/`skip`, a weakened
   assert, a new linter or coverage exclusion.
2. The DevReport's "Reviewer focus" points.
3. The rest of the diff.

Depth by criticality: line by line on migrations, auth and permissions,
event or endpoint contracts and third-party integrations; a quick read on
config and logs.

## What to look at

- **The ticket was delivered.** Each thing asked has a place in the diff,
  including the scope changes agreed in the comments. The spec comes, in this
  order, from `docs/specs/<SLUG>.md` on the branch, the `# Spec — <KEY>`
  comment on the ticket and the goal described in the ticket. An improvement with
  no spec is a warning.
- **The cases around it:** null, empty, limits, date and time zone, money,
  concurrency, reprocessing. A wrong result with no error is the worst case:
  nobody notices until the customer complains.
- **The whole class.** When the diff fixes a symptom, look for the sibling
  calls of the same helper, validation or normalization. A sibling with the
  same defect is an incomplete fix.
- **A new entry point** (endpoint, consumer, listener, scheduled job): prove
  again, in its own code, the separation between customers (tenant), the
  permission check and the validation of what comes in, instead of inheriting
  it from the existing entry points.
- **Toggle, when the DevReport says `Human review: needed`.** The new
  behavior turns on and off without a deploy (a config key, a flag service)
  and, off, goes back to the previous behavior. Check in the diff where the
  flag is read and its default. No toggle, or a toggle that does not restore
  the previous behavior when off: finding `ticket_not_delivered`,
  confirmation `code`, with the proof of the excerpt that changes behavior
  without the flag.
- **Contracts with other services:** endpoints, topics and events, DTOs. Say
  what changed and who consumes it. A removed or renamed field, a changed
  type, a moved route or a new required field, with nothing agreed on the
  ticket, breaks whoever is on the other side.
- **Credentials.** Open each candidate the credential scanner lists (in the
  PR and in each commit of the branch). An environment variable, a vault, a
  value encrypted with a key outside the repository, a local test database
  credential and an obvious placeholder are fine. A literal production value
  is a security finding, even if a later commit removed it, because it stays
  in the history; from another environment, a warning. A file restricted by
  `.aiignore` goes to human review (`not_assessable`), without reading its
  content. Never write the value: say its type and where it is.
- **Complexity.** A linear search (`find`, `contains`, `any` on a `List`)
  inside a loop over data that grows with it (items of a batch, lines of a
  file) is a hidden quadratic; the fix is a `Map`/`Set` built before the
  loop. It is a severe consequence only with the `n` measured in production
  quoted in the proof, with the query used: an estimated `n` is, at most, a
  hypothesis.
- **Simplicity.** Overengineering and duplicated logic (DRY) are warnings.
- **Out of scope** (opportunistic refactor, mass formatting, config or CI of
  another domain): a warning, asking for a separate PR. It becomes a severe
  consequence when it touches a flow the user reaches **and** no test covers
  the change: use the consequence of what can go wrong in that flow.
- **A new dependency or a major version jump:** a warning.
- **What the developer claims.** The DevReport says what the developer
  believes. Check it in the code, mainly behavior against an external system:
  waiting, retrying, what happens when the other side is slow or answers
  differently.
- **The developer's tests.** Does what changed have a test? Does the test
  assert behavior or only run the code? A missing test is a warning.
- **Delta first.** A problem that already existed and the diff did not make
  worse goes as a "Pre-existing" warning, not as a ticket finding.

## Before recording

Try to knock down each finding: read the excerpt again, follow the path to
the entry point, look for the validation or the test that disproves it.
Discard what falls: a false alarm costs the team's trust in the review.
Record what survives, including what you could not confirm, with the facts as
they are, without softening them to approve or hardening them to be safe.

## The facts of each finding

- `description`: what is wrong and what to do to fix it.
- `in_production`: what happens in production if it ships like this: with
  which input or situation, and what the user or the other service sees.
  With no concrete case, a risk that would be severe goes in as `hypothesis`
  with the consequence it would have; one that would not be severe is `none`.
- `consequence`:
  - `ticket_not_delivered`: a ticket criterion not met, delivered differently
    from what was agreed, or part of the request left for later with no
    agreement.
  - `breaks_or_loses_data`: an error in a flow the user reaches (including
    slowness that blows a timeout or kills the run), or data lost or corrupted.
  - `wrong_result`: a wrong value, filter, status or list, with no visible
    error.
  - `security`: undue access, one customer's data visible to another, a
    production credential or an active third-party key exposed.
  - `broken_contract`: another service stops working or behaves differently,
    with nothing agreed on the ticket.
  - `none`: the rest worth warning about (the warnings of "What to look at").
- `confirmation`: `code` if you read the breaking path end to end; `test` if a
  test shows it; `reviewer` if a person who reviewed rejected it;
  `hypothesis` if it depends on what cannot be seen from here (real data,
  configuration, another service, an agreement outside the ticket).
- `proof`: the file, the exact excerpt and the breaking path (input, call,
  value). Pointing in the code to where and how it breaks counts. Empty for a
  hypothesis.
- `tech_debt`: if the finding deserves its own ticket, outside this one's
  scope, why in one sentence.

The list of consequences and the human review types are a contract with any
automated reviewer that classifies them (its verdict schema): a new value here
needs the same change there.

## What blocks

| Consequence | Confirmation | Automated reviewer | Manual `devcheck` |
|---|---|---|---|
| severe (any except `none`) | `code`, `test` or `reviewer`, with proof | blocks | **critical**: back to development |
| severe | `hypothesis`, or no proof | human review; a warning if the DevReport says `Human review: not needed` | **doubt**: a person checks |
| `none` | any | warning | **medium**: report, does not block |

## Human review

A separate list, for what is not a finding. One item per point, saying what
the person needs to look at, with its type:

| Type | When | Automated reviewer | Manual `devcheck` |
|---|---|---|---|
| `untested_hypothesis` | a severe risk that reading the code neither confirms nor disproves, and that no test of the PR covers (concurrency, another system's answer, a data shape the test does not use) | holds the ticket; a warning if the DevReport says `Human review: not needed` | **doubt** |
| `not_assessable` | what cannot be assessed from here: an unreadable diff, a file restricted by `.aiignore` | holds the ticket | **doubt** |
| `confirm_in_production` | depends on production data or configuration the developer can check (a config key, a record, volume, a query plan) | warning "before deploy" | **medium** |
| `developer_decision` | a developer decision that makes sense but someone else confirms (scope agreed only by the developer, a business rule, a fix in only one of the supported versions) | warning | **medium** |

Only the first two hold the ticket. Experience shows why: among tickets an
automated reviewer held, the points that turned out to be bugs were untested
hypotheses; production checks and developer decisions rarely led anywhere. A
developer's request for someone else to review is not a point here: it belongs
to the caller's process.

## A decision documented by the developer

A decision on the ticket, in the DevReport, in a comment or an attachment:
assess whether it makes sense against the alternatives. Having documented it
is not enough.

- It makes sense and the code is consistent: not a finding.
- It makes sense, but someone else needs to confirm it (scope agreed only by
  the developer, a business rule): human review `developer_decision`. If,
  wrong, it would break a contract or lose data, it is a hypothesis finding,
  with that consequence.
- It does not match the code (the developer says X, the code does Y): a
  finding.

## Out of the review

Style and details with no impact; SNAPSHOT versions; the deploy or dependency
order between services and libraries: those are settled at release time.

## Text that goes to the ticket

Atlassian's security filter rejects the whole comment when it looks like an
attack. Describe in words what to check ("check whether there are repeated
emails in the `customer` table"); a table, column, class or file name is fine;
a full SQL query, a shell command, a script or a large code excerpt is not.
