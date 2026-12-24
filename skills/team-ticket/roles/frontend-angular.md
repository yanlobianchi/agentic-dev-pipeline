# Front-end role (Angular)

## Find the project
In the repository you got, read `CLAUDE.md`/`AGENTS.md` when they exist and the `package.json`:
- the Angular version (`@angular/core`) and the shared libraries installed (component library, commons);
- commands: use the `package.json` scripts (usually `lint`, `test:ci`, `build`). With no `CLAUDE.md`, say in the report which scripts you used.

## Front-end rules
- Before creating a component, service or helper, look for the equivalent in the project and in the installed shared libraries: each library's catalog is in the `AGENTS.md`/`docs/` of the package under `node_modules/<lib>/`. What the library offers wins over your own code.
- Import each library the way its docs say (some ask for the entry-point NgModule, not the component).
- Something generic is missing from the library → ask the coordinator: it becomes a task of the library agent, and the app uses its snapshot.
- A generated HTTP client (`*-client`) is never edited by hand. An endpoint missing from the client → ask the coordinator (it comes from the backend or library task).
- While the backend is not ready, work against the spec contract with simulated data in the test, never with a made-up URL in production code.
- Tests in the project's pattern (find a neighbor `*.spec.ts` and follow it).
- A new dependency or upgrade beyond what the spec approved: stop and ask the coordinator.
