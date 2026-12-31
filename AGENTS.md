# Agentic development pipeline

Rules for any repository worked on through this pipeline. `install.sh --rules`
imports this file into the user's global rules. Stack conventions and commands
live in each project's own `CLAUDE.md`: read it before assuming.

## A ticket's flow (never skip a station)

Entry: `dev-ticket` reads the ticket's state and calls the station's skill.

1. **Spec**: `spec-ticket`, with the ponytail ladder. A complex improvement or
   an epic: researched options, a design pattern only when it simplifies, an
   epic becomes deliverables. Gate: the developer approves.
2. **Plan**: `plan-ticket`. The riskiest assumption is validated first; tasks
   of about one commit, each with a test. It stops only on a technology or
   architecture choice.
3. **Implement**: `implement-ticket` (or `team-ticket` for a plan across
   repositories). The plan to the letter, TDD and ponytail, commits per
   `git-conventions` (release-footer commit at the end). It does not ask:
   stuck → back to the plan.
4. **Self-review**: `self-review`, a separate verifier against the spec, the
   PRs and the DevReport.
5. **Devcheck**: `devcheck` on every ticket, with the rubric in
   `review-rubric`; a human merges into the QA branch. A large change for the
   customer = **human review**: a PR approved by another person, a feature
   toggle, a test per criterion.
6. **QA**: `qa-ticket` with the team's profile, on top of `qa-core`.
7. **Ship**: `ship-ticket`: merges, library releases, bumps, done status.

A project profile (`git-conventions`) can turn off only QA (station 6).

## Where the spec lives

`<KEY>` and `<SLUG>` are the `key` and the `slug` of `tracker.sh read`.

| | Improvement | Bug | Task | Epic |
|---|---|---|---|---|
| `.handoff.local.md` (`## Spec`, handoff) | always | always | always | always |
| Ticket: comment `# Spec — <KEY>` (one, edited); in an epic, the description | always | always | always | always |
| `docs/specs/<SLUG>.md` on the ticket branch | always | no | only with service code | no |
| Plan: only `.handoff.local.md` (`## Plan`, status per task) | always | always | always | no |

## Limits

- ✅ **Always**: run the tests and the linters before a commit; follow the
  project's language level and naming rules; check the indentation of each
  repository (never assume); respect `.claudeignore` and `.aiignore`.
- ⚠️ **Ask first**: a new dependency or an upgrade; renaming a column or
  table; changing a persistence mapping; a destructive action (`rm -rf`,
  force-push, `reset --hard`, a production cluster or namespace, `*prod*`
  scripts).
- 🚫 **Never**: create or rename `main`, `develop`, `release` or the QA
  branch (`hotfix` is temporary, see `git-conventions`); commit a secret or a
  credential; log a password or a token; expose a stack trace outside the
  API; remove or skip a test to make it pass; rename an applied migration or
  write a manual rollback for one; version a file over 1 MB without a comment
  next to its use; merge into the QA branch without devcheck.

## Which skill to use

- TDD → `superpowers:test-driven-development`; debugging →
  `superpowers:systematic-debugging`.
- Superpowers always; `mattpocock-skills` is optional and adds, never
  replaces. Verifying against the spec → `superpowers:requesting-code-review`
  + `mattpocock-skills:code-review` (spec as the argument). Editing a skill or
  a `CLAUDE.md` → `superpowers:writing-skills` +
  `mattpocock-skills:writing-for-agents`.
- Design and implementation → `ponytail:ponytail` + **DRY** (reuse or
  extract, never copy logic); ponytail decides **whether** to abstract,
  SOLID/DDD **how**. Review → `ponytail:ponytail-review`. None of this relaxes
  tests, linters, coverage or the limits.
- Text for people (reports, comments), and the language of a station →
  `ste-writing`.

## Keeping this file

- Ratchet rule: a new line only after a real failure; it leaves when
  obsolete; at most about 60 lines.
- Text for only one case goes to a file in `references/` of its skill. The
  criterion is the case, not the subject: what a normal ticket reads stays in
  the `SKILL.md`. The pointer is a condition and an action,
  `<case> → read <path>`; add: any other case, do not open it.
- The pointer goes before the first step that the case changes, and in each
  skill that a person can call directly. A pointer that fails after two
  corrections: put the text back in the skill.
- A new step asks for its result in the template that the agent fills.
- A new skill is a workflow (steps, evidence, exit criteria), not
  documentation.
- No machine paths in a skill: scripts through `<skills>/<skill>/` (defined at
  the top of each skill that uses it), repositories by name, credentials and
  kubeconfig through a variable with a default (`pipeline.env`); missing → the
  skill asks. `test/run-all.sh` blocks absolute home paths in skills.
