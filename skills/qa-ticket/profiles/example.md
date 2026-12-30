---
profile: example
projects: EX example-org/example-shop
login: manual
environment: qa
alternative:
slots: 0
chat-space:
base-branch:
release-branch:
hotfix-branch:
qa-branch:
qa: on
---

# QA profile: example

A template. Copy it to `<QA_PROFILES_DIR>/<team>.md` and replace every
section with what holds for your product. Keep the section titles: the
skills read them by name. Extra files of the profile (a module with
scripts) go in `<QA_PROFILES_DIR>/<team>/`. The skill does not change.
"Profile" of `git-conventions` explains the branch fields, `qa` and the file
that a repository can have over this one.

## Domain rules

- A paid invoice never changes: a correction is a new invoice.

## Environments

| Application | QA URL | Kubernetes context | Namespace | Deployment |
|---|---|---|---|---|
| web app | `https://app.qa.example.com` | `qa` | `app` | `app-web` |
| API | `https://api.qa.example.com` | `qa` | `app` | `app-api` |

Local: `http://localhost:4200` (web), `http://localhost:8080` (API).

## Deployed version (`qa-core` step 3)

- Tag rules: the image tag `*-qa.*` comes from branch `qa`; `main-SNAPSHOT`
  comes from `main` (`IMAGE_TAG_RULES` in `pipeline.env`).
- With `OUT`: say what is missing (merge into `qa`, a new build). To deploy,
  use the CD system's sync; never improvise a merge, commit, push or build.

## Alternative environment

None. When there is one, say here when it may be used (always with the
person's yes), how to check it answers, and what does not hold there (version
not checked, test data limited to one tenant).

## How to validate (`qa-core` step 5)

- The main form is the application screen.
- State the screen does not show: the database (`psql "$PG_QA"`) or the admin
  API.

## Login and screen

- Manual login (section "Login" of `qa-ticket`) through the QA SSO.
- Login screens, which the manual login wait leaves behind: `/login`,
  `/auth/realms/`.

## External dependencies

Operations that write into a customer or third-party system. The skill never
triggers them, in any mode: not on screen, not through a job, not through the
API.

| Screen or menu | Action | Route | What it does outside |
|---|---|---|---|
| Billing › Export | Send to ERP | `POST /billing/export` | writes invoices in the customer's ERP |

Label rule: before clicking, read the label. Do not click an item with "Send
to", "Sync to ERP", "Post payment". A step that depends on one of them becomes
"validate in production" in the report.

## Test data (`qa-core` step 4)

- Test data is per tenant: use the test tenant `qa-tenant`.
- Before asking, try in this order: another screen of the application; the
  admin API; the QA database.
- Mark every record you create with `qa-<SLUG>` and remove it in the
  cleanup.

## Common mistakes

| Mistake | Fix |
|---|---|
| Testing in another tenant | Only `qa-tenant` holds test data. |
