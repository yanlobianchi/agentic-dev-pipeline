# Security: credential candidates

Read this file only when `scan-credentials.sh` prints a line. Open each candidate: a candidate is not a finding.
Never write the value: say its type and where it is. In a review, `review-rubric` gives the severity of a finding.

| Candidate | Verdict |
|---|---|
| `${VAR}`, `System.getenv`, a vault, a Kubernetes Secret, a value encrypted with a key outside the repository, the conventional credential of a local test database (H2, Testcontainers, docker-compose), an obvious placeholder | accepted |
| A literal fallback (`${X:password}`, `getenv('X') ?: 'password'`), Base64 or other obfuscation, a URL with `user:password@`, a literal `Authorization` header, JAAS with `password=`, a private key | finding |
| Only in the history (`hist`) | the same verdict: the push publishes it. A finding there needs a history rewrite, a destructive action: ask the developer first |
| `restricted <file>`: a changed file of `.aiignore` | do not read it. Before the PR, the developer checks it and says so in the DevReport (Reviewer focus). In a review, it goes to human review (`not_assessable`) |
