# Lessons log

A lesson stays in the project, in `docs/lessons/<SLUG>.md` of the ticket's main repository: one file for each ticket, only when there is a lesson.
Read this file only when a trigger occurs. `<lessons>` is `bash <skills>/dev-ticket/scripts/lessons.sh`.

## When

Both conditions are necessary. With no lesson, write nothing.

1. A trigger occurred:

   | Trigger | Event |
   |---|---|
   | `stuck` | a ⛔ task, or an assumption of the plan that fell |
   | `spec-changed` | the code or the tests changed an approved spec |
   | `sent-back` | a blocker of `self-review`, a critical finding of `devcheck`, a rejected QA |
   | `escaped` | a defect that an earlier station did not catch |
   | `workaround` | the instruction or the script of a station did not fit the case |

2. The lesson changes what a station does in **another** ticket. A bug of only this code is not a lesson.

One case gives one lesson, from the station that finds it. With two triggers, use the first that fits, from the bottom of the table.

## Format

```markdown
## Lessons (v1)
- **Lesson:** devcheck · escaped
  - **Context:** a commit of the type fix, with the issue number right after the type
  - **Symptom:** the merge closed the issue before the QA
  - **Decision:** the number goes at the end of the message
  - **Evidence:** commit ba27837 closed the issue at the merge
```

In wiki markup (the QA Report): `h2. Lessons (v1)`, `* *Lesson:* qa · sent-back`, `** *Context:* a context`.

- The first line has the station where the case showed up (`spec`, `plan`, `implement`, `self-review`, `devcheck`, `qa`, `ship`) and the trigger.
- The language: "Language" in `ste-writing`.
- Every field is necessary, with 300 characters at most. A report has 3 lessons at most.
- **A person understands the lesson with only the repository.** The ticket and the PR can disappear when the project changes its host. In Evidence, give first what
  is in git: a commit, a path, a test. The number or the link of a PR or ticket only complements it. When the fact exists only outside git, summarize the fact.
- **No customer data, credential or name of a company or person**: write the role ("a customer"). The git history is permanent, and the script does not know every name.

## Record

| Who | Do |
|---|---|
| `spec-ticket`, `plan-ticket`, `self-review` | on the ticket branch: `<tracker> read <id> > <ticket.json>`, then `<lessons> commit <ticket.json> [<file with the section>]`. It also takes the lessons of the reports on the ticket. The next push of the branch publishes it |
| `devcheck`, `qa-ticket` | put the section in the report, and run `<lessons> check <report>` before you publish it. `plan-ticket` or `ship-ticket` copies it to the file |
| `ship-ticket`, after the merge | `<tracker> read <id> > <ticket.json>`, then `<lessons> pr <ticket.json> <destination of the ticket's PR> [<file with the section>]`. It opens a PR only for lessons that are not on the base. **Never merge that PR**: a person reads it first |

`<tracker>` is in `tracker.md`. With no credential, write in `<ticket.json>` the fields `tracker`, `id`, `key` and `slug` of that contract, and give
each section in a file.

- A station notes a workaround as a line `Workaround: <what did not fit>` in `.handoff.local.md`. `self-review` records these lines. A case that comes after its PR
  is open: `commit` and push, and the same PR takes it.
- Never edit the lessons file by hand: the script checks each lesson before the commit.
- Exit 1: the script refused a lesson, and recorded the others. Correct the text and run it again. If you cannot, leave the lesson out and tell the developer.
  A lesson never delays the work of the station. For a refused lesson of a comment, give the corrected text in a file. The comment gives exit 1 again in each run.
- The check can refuse ordinary text, such as `token: missing`. Use other words.
- The destination branch is gone (a hotfix)? Use `<release-branch>`.
- To take a lesson out before the merge, take it out of the comment too. If not, the next run records it again.
- Exit 3: a setting, git or the git host failed. The message says what to do.
- The warning about `LESSONS_DENYLIST` goes in your summary to the developer: nobody checked the names.
- `commit` can say that the release-footer commit is not the last one. Then make a new one (`git-conventions`). The PR of `ship-ticket` does not need one: it changes
  no code.
- `retro-ticket` turns the lessons into changes of the pipeline, on request. It keeps its own ledger: do not mark a lesson as handled.
