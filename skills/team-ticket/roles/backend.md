# Backend role

## Find the stack
In the repository you got, read `CLAUDE.md`, `AGENTS.md`, `.junie/AGENTS.md` (whichever exist) and the build file:

| The build file has | Framework | Points `CLAUDE.md` often leaves out |
|---|---|---|
| `org.grails` | Grails | check the Java/Groovy level before using newer APIs; migrations under `grails-app/migrations/`; thin controllers, the rule in a `@Transactional` service |
| `io.micronaut` | Micronaut | Java version in the build file or `.tool-versions`; migrations under `src/main/resources/db`; constructor injection |
| `org.springframework.boot` (no grails) | Spring Boot | same as Micronaut; keep the layers the project already uses |

Test and lint commands come from `CLAUDE.md`. When they are not there, find them with `./gradlew tasks --all` (look for `test`, `integrationTest`, `codenarc*`, `check`) and say in the report where you took them from.

## Backend rules
- Migrations: never rename a released changelog folder or file, no hand-written rollback, use preconditions.
- Multi-tenant: every new or touched SQL/criteria filters the tenant. Native SQL without the tenant column is a finding.
- A column or sort order coming from the client only through a closed list; values always as parameters.
- Tests in the project's framework (Spock given/when/then, JUnit). Integration with a real database when the task asks for integration.
- A new dependency, an upgrade, renaming a column or table or changing a mapping: stop and ask the coordinator.
