# AGENTS.md - Homelab

This repository is the single working copy for Homelab development.

## Repository Flow

- Work from this repository root only.
- `origin` is the primary GitHub remote.
- `gitea` is an optional mirror remote only.
- Do not use the old Gitea working copy for new work.
- Keep `main` tracking `origin/main`.

## Branch Strategy

- Use `main` for normal owner-directed changes, release preparation, and release follow-up commits.
- Create a short-lived branch for larger/riskier work, external PR review, or changes that should not block release work.
- Prefer branch names like `feat/service-name`, `fix/issue-name`, `docs/topic`, or `ci/topic`.
- Use a separate git worktree only when another uncommitted task is already in progress and switching branches would risk mixing changes.
- Do not merge or close external PRs without reviewing the diff and running the relevant checks.

## Development Rules

- Make focused commits with clear messages:
  - `feat: ...`
  - `fix: ...`
  - `docs: ...`
  - `ci: ...`
  - `chore: ...`
- For release-bound changes, update both platform versions together:
  - Android: `HomelabAndroid/app/build.gradle.kts`
  - iOS: `HomelabSwift/Homelab/Info.plist`
- Keep Android `versionCode` and iOS `CFBundleVersion` aligned.
- Keep Android `versionName` and iOS `CFBundleShortVersionString` aligned.
- Do not commit generated release binaries (`.ipa`, `.apk`, `.aab`) unless explicitly requested.

## Verification Policy

- Run local checks based on the files touched; do not run every build for every change by default.
- Docs-only changes (`README.md`, `AGENTS.md`, license, markdown, screenshots) do not require local Android or iOS builds.
- Android-only code/resources require the Android compile check; run Android unit tests when logic, networking, parsing, storage, or ViewModels change.
- iOS-only code/resources require the iOS compile check; run iOS unit tests when logic, networking, parsing, storage, or model behavior changes.
- Cross-platform service changes, shared release metadata, or version bumps require both Android and iOS compile checks.
- Release publishing with user-provided signed `Homelab.ipa` and `Homelab.apk` does not require rebuilding locally unless source code changed in the same task.
- After pushing to `main`, always inspect the GitHub Actions `CI` run. The task is not complete if CI fails.

## Build Checks

Android compile check:

```bash
cd HomelabAndroid
GRADLE_USER_HOME="$PWD/.gradle-home" \
JAVA_HOME=$(/usr/libexec/java_home -v 21) \
./gradlew :app:compileDebugKotlin --console=plain
```

iOS compile check without launching simulators:

```bash
cd HomelabSwift
xcodebuild build \
  -project Homelab.xcodeproj \
  -scheme Homelab \
  -configuration Debug \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath /private/tmp/homelab-ios-dd \
  CODE_SIGNING_ALLOWED=NO
```

## Test Checks

Android unit tests:

```bash
cd HomelabAndroid
GRADLE_USER_HOME="$PWD/.gradle-home" \
JAVA_HOME=$(/usr/libexec/java_home -v 21) \
./gradlew :app:testDebugUnitTest --console=plain
```

iOS unit tests require an available iOS simulator:

```bash
cd HomelabSwift
xcodebuild test \
  -project Homelab.xcodeproj \
  -scheme Homelab \
  -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -derivedDataPath /private/tmp/homelab-ios-test
```

If the exact simulator is unavailable, list devices with `xcrun simctl list devices available` and adjust the destination.

## Release Flow

- Release builds are manual unless signing automation is explicitly added later.
- The user provides the final signed `Homelab.ipa` and `Homelab.apk`.
- Create a GitHub release with tag `vX.Y.Z` and upload both assets.
- The `Update AltStore Source` workflow updates `apps.json` and `app-version.json`.
- After the workflow succeeds, pull `origin/main`.
- Push `main` to `gitea` only as a mirror if desired.

## Manifest Rules

- Do not manually edit `apps.json` or `app-version.json` for normal releases.
- The release workflow extracts iOS build metadata from the uploaded IPA.
- Always verify after a release:
  - `app-version.json.latest`
  - `apps.json` latest version entry
  - IPA/APK URLs point to the new release
  - GitHub Actions run status is `success`

## Platform Notes

- SideStore and AltStore Classic/World are supported through the IPA source.
- Keep README wording specific: use "AltStore Classic / SideStore" when discussing sideloading.

## graphify

This project has a knowledge graph at graphify-out/ with god nodes, community structure, and cross-file relationships.

When the user types `/graphify`, use the installed graphify skill or instructions before doing anything else.

Rules:
- When graphify-out/graph.json exists, use the graph before your first grep, search or source-file read for a codebase question, and put this rule in every subagent prompt that explores code. For a precise structural lookup, run a terse `file:line` command — `graphify def NAME`, `graphify callers NAME` / `graphify callees NAME` (add `--depth 3` for callers of callers), `graphify chain FROM TO`, `graphify importers FILE`, `graphify tests NAME`, or `graphify outline FILE`; `callers` already cross-checks with rg, so do not grep again to confirm. Use `graphify query "<question>"` for a broad question about how a feature spans files. Read raw files only for the lines these commands point to. Use `graphify path "<A>" "<B>"` for relationships and `graphify explain "<concept>"` for focused concepts. When the answer is under a Markdown heading, `graphify section "<heading>"` prints that section's text, so the .md need not be opened. These return a scoped subgraph, usually much smaller than GRAPH_REPORT.md or raw grep output.
- Dirty graphify-out/ files are expected after hooks or incremental updates; dirty graph files are not a reason to skip graphify. Only skip graphify if the task is about stale or incorrect graph output, or the user explicitly says not to use it.
- If graphify-out/wiki/index.md exists, use it for broad navigation instead of raw source browsing.
- Read graphify-out/GRAPH_REPORT.md only for broad architecture review or when query/path/explain do not surface enough context.
- After modifying code, run `graphify update .` to keep the graph current (AST-only, no API cost).
- A committed graphify-out/graph.json is rewritten whole on every build, so a large diff to it in a pull request is expected. Do not flag it as churn or suggest skipping the graph rebuild or its hooks.
