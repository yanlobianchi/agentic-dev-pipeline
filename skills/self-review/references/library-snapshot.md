# Snapshot: a ticket that changes a library and the service that uses it

Read this file only for such a ticket, or to publish a library snapshot by hand.

The service is tested and goes to its PR with the library built from the
ticket branch, published as a snapshot. Do not wait for the library merge.

1. In the library, on the ticket branch with everything committed, publish the
   snapshot with the command from its `CLAUDE.md` or `AGENTS.md` (e.g.
   `./gradlew publish` or `uploadArchives`; for npm, the library's snapshot
   script). Read the version it publishes first
   (`./gradlew -q properties | grep ^version`): versioning plugins often
   derive it from the branch and ignore `-Pversion`.
2. Check what reached the registry through its search API (for Nexus:
   `GET /service/rest/v1/search/assets?repository=<snapshots>&name=<artifact>&maven.baseVersion=<version>`).
   A registry directory listing always answers 200 and proves nothing.
3. In the service, change the version in the build file and run its quality
   gates (Step 3 of `self-review`) with `--refresh-dependencies` (otherwise
   Gradle uses the cached jar).
4. If publishing fails with **500 on `maven-metadata.xml`**, the jar and the
   pom may still be uploaded while `-SNAPSHOT` does not resolve. Use the
   timestamped version of the published jar in the service
   (`<version without -SNAPSHOT>-<yyyyMMdd.HHmmss>-<n>`, from the jar name in
   the search of item 2) and comment in the build file why it is there.
   Publishing again only creates another timestamp. With no snapshot command
   or no registry credential, it is missing infrastructure: tell the
   developer what is missing.
5. In the DevReport (Risk), say the service is on the snapshot and that the
   library's final version (from its merge) enters the service before the
   service's own merge.
