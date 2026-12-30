# Retest: the ticket came back from a rejected QA

The ticket already came back from a rejected QA if there is an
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
