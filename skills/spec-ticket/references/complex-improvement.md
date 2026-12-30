# Complex or technical improvement

1. Research how the code already solves a similar problem, and primary
   sources (official docs).
2. No decision covers the choice → build 2-3 options with pros and cons (complexity,
   maintenance, risk, effort) and a recommendation. **Always show them to the developer**,
   even when they already have an approach: theirs joins the comparison.
3. Design patterns (Strategy, Template Method, Adapter, Chain of
   Responsibility…): consider them when there are many variations or
   integrations; adopt one only if it makes the code simpler to maintain
   than a direct if/else. Then it is the "minimum" rung of the ponytail
   ladder, not speculative abstraction. Record it under "Options considered".
4. SOLID and DDD shape the structure: ponytail decides **whether** an
   abstraction exists; SOLID and DDD decide **how** it looks once it does.
   One responsibility per class; dependency inversion only at an
   integration boundary (external service, message broker), never "just in
   case"; names and boundaries from the business domain, one context per
   service. With `mattpocock-skills`, also use `domain-modeling` and
   `codebase-design`, with no `CONTEXT.md` in the repository without the
   developer's OK. An ADR comes only from
   `<skills>/spec-ticket/references/decision.md`.
