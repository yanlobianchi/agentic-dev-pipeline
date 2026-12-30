# QA of a GitHub issue

The scripts `gate.sh`, `send-back.sh` and `publish-report.sh` are for Jira.
A GitHub issue has only manual QA. Automatic mode: stop with the reason
"automatic QA is only for Jira", without writing. Manual mode follows the
steps of `qa-core` with these changes (`<tracker>` is
`bash <skills>/dev-ticket/scripts/tracker.sh`; contract in
`<skills>/dev-ticket/references/tracker.md`):

| Step | Instead of the Jira script |
|---|---|
| Preflight | a `MISSING` Jira credential does not stop the QA |
| Gate | `<tracker> read <ref>`: the `stage` is `ready-for-qa` or `qa`. Write the last trusted comment with `kind: devreport` to a file and run `bash <skills>/devcheck/scripts/check-devreport-qa.sh < <file>`. Exit 1 → the Send-back row, with the `missing:` lines |
| Take | `<tracker> status <id> qa` |
| Send-back | `<tracker> comment <id> <file>`, then `<tracker> status <id> ready-for-dev` |
| Publish | the report in markdown, with `<tracker> comment`. Then `status`: APPROVED → `ready-for-release`, REJECTED → `ready-for-dev`, INCONCLUSIVE → no change. The API cannot attach a file: the screenshots stay in the local folder, and the report says so |
