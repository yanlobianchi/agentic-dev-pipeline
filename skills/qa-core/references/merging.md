# Merging the script of a person with the automatic one

With an automatic script (reviewer QA script,
DevReport, description) and a human script (a comment by a person on the
ticket that says how to test — developer, analyst, product owner, another
QA, any title or format; bots do not count), merge both into an optimized
QA, with the human points first:

- Every human scenario, step and expected result goes in whole, in its
  order and with its test data, and goes first, so it is the last to suffer
  from a budget or usage limit.
- The automatic script complements it: steps and regression the human does
  not cover go after; the automatic regression runs whole, added to the
  human one.
- Same action and same expected result in both become one TC, with the
  fuller test data and the human expected result. Automatic TCs of the same
  scenario, screen and data join into one sequence, to spend fewer
  screenshots and steps.
- A conflict of expected result, data or order: the human one wins, and the
  divergence goes in the report. If the automatic script says it does not
  simulate a step and the human asks for it, try the human's, respecting
  the product's guards. Between two humans, the latest comment wins and the
  other becomes a note.
- Mark the origin of each TC (`developer`, `analyst`, `reviewer`,
  `devreport`, `description` or `both`) in the record and in the report,
  with who wrote each source and what was merged.
