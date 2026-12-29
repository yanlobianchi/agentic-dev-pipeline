# Decision of architecture or technology

Read this file only when a choice meets **all three** conditions:

1. Two or more options stay after the ponytail ladder and the rules of the project.
2. It is about architecture or technology: a structure, a contract between services, a data model, a library or a platform.
3. It is expensive to reverse (a migration, or a coordinated change in more than one service), or other tickets must follow it.

A condition fails → no matrix and no ADR. The spec compares the options in its own text, as usual.

## 1. Find the decision that exists

In each repository that the choice touches. `<base-branch>` is in "Profile" of `git-conventions`.

```bash
git fetch -q origin
git grep -iE '^(# |status:)' origin/<base-branch> -- ':(top,glob)**/adr/*.md' ':(top,glob)**/adrs/*.md' ':(top,glob)**/decisions/*.md' ':(top,glob)**/adr-*.md'
```

It prints the title and the status of each ADR in the usual folders. Open only an ADR about the same subject: a status that is not in the output is inside it.

- **An accepted ADR covers the choice** → follow it, and cite its path in the Design. Stop here: no matrix and no new ADR.
- **A fact of that ADR is not true any more**, its "Revisit when" occurred, or the ticket cannot follow it → go on. The new ADR replaces it.

## 2. Context of the project

`context.md`, in the folder of the ADRs (step 4), has one row for each criterion:

```
# Project context

| Criterion | Value | Source | Date |
|---|---|---|---|
| Size | 3 services, about 200 requests per minute | `deploy/`, dashboard | 2026-12-28 |
| Cost | only free or self-hosted tools | the developer | 2026-12-28 |
| Criticality | stops the billing of the customers; no on-call | the developer | 2026-12-28 |
| Team | 1 to 3 people, Java | `git shortlog -sn`, build files | 2026-12-28 |
| Business | an audit each year | the developer | 2026-12-28 |
```

- All rows filled → ask nothing. The gate shows the rows that decide, and the developer corrects them there.
- A row is absent → fill it with what the repository proves. Ask the developer all the others in **one** message. No answer → `unknown`.
- Write ranges and roles. Never a name of a person or a customer, a contract value or a credential: the git history is permanent, and public in a public repository.

## 3. Matrix

1. Write what is necessary. An option that does not comply goes out, with the reason in one line.
2. Before you fill a cell, take from the context the one or two criteria that decide.
3. Two or three options in the columns, the five criteria in the rows.
4. A cell is a fact about that option. **Every cell ends with its source in parentheses**: a path, a measurement, a link to official docs or a row of `context.md`.
   No source → `(assumption)`.
5. **No score, weight, sum or symbol for good and bad.** They hide who chose the weight.

A cell that decides is an `assumption` → the plan validates it first (Step 2 of `plan-ticket`). A row of the context that decides is `unknown` → the Decision says so,
and the gate asks for it again.

## 4. ADR

The matrix and the ADR go together: one ADR for each decision, one page at most. Folder: the one that the project already has, with its format and its names. None
→ `docs/adr/YYYY-MM-DD-<title-with-dashes>.md`.

```markdown
# <the decision, in one sentence: "Use X for Y">

Status: accepted
Date: YYYY-MM-DD
Ticket: <link>
Supersedes: <file of the old ADR; without one, delete this line>

## Context
<the problem, what is necessary, and the options that went out>

## Options
| Criterion | <A> | <B> |
|---|---|---|
| Size | | |
| Cost | | |
| Criticality | | |
| Team | | |
| Business | | |

## Decision
We will <...>. Decided by: <the one or two criteria, and why>.

## Consequences
<what we lose, and what other tickets must do now>
Revisit when: <a fact that a person can observe, with its number>
```

- A person understands it with only the repository: the ticket can disappear when the project changes its host.
- Rows where the options are equal become one row: `No difference: <criteria>`.
- **Replacement**: the new ADR has `Supersedes:`. In the old one, change only the status, to `superseded by <new file>`, in the same commit. After the merge,
  nothing else in an ADR changes.

## 5. Gate and save

- The matrix is only in the ADR. "Options considered" of the spec has its path and the decision in one sentence.
- Show the spec and the ADR together at the gate. Nothing goes to the repository before the approval.
- Before the commit, `cat <the new files> | bash <skills>/dev-ticket/scripts/lessons.sh scan`. Exit 1 prints the rule that a text breaks: correct it. The script
  does not know each name, so read the text too.
- Approved → the ADR and `context.md` go in the ticket branch, in the main repository of the ticket, in the commit of the spec. A ticket with no spec file:
  a commit `docs:` of their own.
- **The decision is about other repositories too** → in the ticket branch of each one, an ADR with only the title, the status and `Decision: <repository>, <path>`.
  The search finds it there.
- The implementation changes the decision before the merge → correct the ADR, with Step 6 of `spec-ticket`.
- **Epic**: it has no branch. "Options considered" of its description has the full text of the ADR, and the first deliverable has the criterion "the ADR is in the
  repository". Until then, each child reads the description of the epic. The spec of that child ticket saves the file, and leaves only the path in the description.
