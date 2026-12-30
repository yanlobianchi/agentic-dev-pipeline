# Commit and PR title of a GitHub issue

The number goes at the end, in parentheses:

```
<type>[(scope)]: <description in the imperative> (#9)
```

```
feat: add CSV export to the billing report (#9)
fix: keep the retry count after a restart (#9)
```

GitHub closes an issue when a commit on the default branch has a closing
keyword right before the reference: close, fix or resolve, also with -s, -es,
-d or -ed, with or without a colon. So the type `fix` with the number after it
closes the issue at the merge, before QA. Only `ship-ticket` closes a ticket.

- The rule is the same for every form of the reference: `#9`, `owner/repo#9`,
  `GH-9` and the link.
- It covers the commit message, the PR title (the merge can copy it to the
  commit message) and the PR description. There, write `Part of #9`.
- This rule wins over the history of the repository.
