# Changelog

The top version here is the release: when it changes on `main` and the tests pass, CI creates the
tag and GitHub release from its entry.

## [0.4.0] — 2027-01-02

- **Go to failed test** (new `tests` plugin): Alt+Cmd+F or *Tests: Go to Failed Test…* lists the
  failures in the Maven and Gradle test reports and opens the chosen test file at the failing line,
  in `$EDITOR` in a split (or any editor you configure). Works for Java and Kotlin;
  `rex do test_failures test=…` for scripts and agents.

## [0.3.0] — 2026-12-20

- **Run Spring Boot app** in the Maven goal list (`spring-boot:run`) and the Gradle task list
  (`bootRun`).

## [0.2.0] — 2026-12-18

- **Gradle** plugin: Alt+Cmd+G or *Gradle: Run Task…* runs a task for the focused pane's project in
  a split, with `./gradlew` and the project's JDK; `rex do gradle_run` for scripts and agents.
- README links cc-rex under "Related".
- Releases are automatic from this CHANGELOG.

## [0.1.0] — 2026-12-15

First release, with three plugins for the Rex terminal:

- **Maven**: pick a project and a goal; the build runs in a split pane that closes when it succeeds.
- **Docker**: build and run images, run Compose commands, and stop or remove containers from the command palette.
- **Go to Tab**: jump to any tab in any session by typing part of its name, including tabs you renamed.
