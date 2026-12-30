# Replan, or fix a ticket that came back

- **Replanning** (a ⛔ task with a blocker from `implement-ticket`): keep the
  ✅ tasks and rewrite from the stuck one. The blocker's Proposal is the
  starting point; the fallen assumption stays marked; one line in the "Plan
  log". A technology or architecture choice → Step 3 of `plan-ticket`. A
  change to an AC, the design or the scope → `spec-ticket` Step 6.
- **Fix** (a `self-review` blocker, a devcheck or QA report): each blocker
  or finding becomes a task at the end of the plan, numbered from the last
  one, with the report as evidence; up to 7 per round. The "Plan log" line
  names the source and the date ("fix from the devcheck report of
  2026-10-22") — that is how `dev-ticket` knows the report was handled.
- **Both**: before the first task, record the lessons, also those of the
  reports: `<skills>/dev-ticket/references/lessons.md`.
- **Leaving the loop**: the "Plan log" already has 2 lines for the same reason
  (same task, assumption or blocker) → `spec-ticket` Step 6, which shows the
  developer that the spec's bet is wrong.
