# The QA section of the DevReport, with manual QA needed

The section holds for every product. Its reader is the QA skill
(`qa-ticket` with the team profile), which runs each TC with no human (API,
SQL, browser driven by the agent). Write commands and observables, in short
lines.

- **TCs**: every acceptance criterion covered by at least one TC (the error
  path of a criterion is its own TC) + **TC-R**, the regression of the main
  flow touched.
- **Automated QA**: `yes` when QA runs in the QA environment, without the
  developer machine. `no`, with the reason, when it only runs locally (e.g.
  it takes a shared service down).
- **Environment**: where QA runs.
- **Services**: each app QA checks as deployed, with its namespace.
- **Test data**: how to build the scenario of each TC: the recipe call with
  its parameters (a seed script, a mock flag plus a config key). With no
  recipe, the steps or the minimal SQL marked `qa-<SLUG>`.
- **User**: the product's QA user. A password never goes into the DevReport.
- **Step** = one action: `METHOD /path` + body, SQL with the database,
  triggering a job or flow, or a screen (URL + element + action). Up to ~5
  per TC.
- **Expected** = a checkable observable: a column or status in the database,
  HTTP code + field, an event on a topic, text on the screen.

## Template

It goes after the line `**Manual QA:** needed`, in the section `## QA`:

```markdown
**Automated QA:** <yes | no — reason, e.g. only runs on the developer machine>
**Environment:** <qa | local | another named environment>
**Services:** <app (namespace)>, ...
**User:** <the product's QA user | not needed>
**Test data:** <recipe + parameters | none>

| TC | Criterion | How | Environment |
|---|---|---|---|
| TC1 | AC1 <summary> | API / database / screen | qa / local |
| TC-R | Regression: <main flow> | ... | qa |

**TC1 — <title>**
Given: <initial state / test data of the TC>
1. <executable action>
Expected: <observable>
```

The required labels of the QA section are in the contract
`<skills>/self-review/references/devreport-qa.fields`: `devcheck` checks the section with
`<skills>/devcheck/scripts/check-devreport-qa.sh` and sends a ticket with
QA and an incomplete section back to **Ready for Dev**.
