# CLAUDE.md

## Swift 6 hard rule

**Automated issue-intake worker contract:** in the non-interactive issue-to-PR workflow, save the requested source and test edits in the worktree. Do not personally commit, push, or open the PR because the wrapper publishes a validated saved diff. Before responding, run `git diff --check`, report `git diff --name-only`, run required tests in the foreground (never background them), and audit the actual saved diff against the issue. A prose-only description is not a deliverable.

Voxglass is fully on Swift 6 language mode with complete strict-concurrency checking and is kept as warning-free as the selected toolchain permits. Do not introduce or permit any deviation, mixed Swift modes, warning suppression, or unexplained concurrency escape hatch. A commit runs `swift test` only; release verification includes the simulator smoke suite and CI checks.

## Git workflow — always a PR, never a direct push to main

**One task, one small branch, one PR, squash-automerge — direct push to `main` is blocked.** GitHub branch protection on `main` requires a pull request plus the `validate`, `Compile (iOS)`, `Logic Tests (swift test)`, and `Guarded Tests` status checks; a bare `git push origin main` is rejected by GitHub itself (`GH013`, "Changes must be made through a pull request"). There is no local-merge-then-push shortcut, no matter how small the change. The workflow, per task:
1. Commit to a small, disposable, task-named branch off `main`.
2. `git push -u origin <branch>`, then `gh pr create` into `main`.
3. `gh pr merge <PR> --auto --squash --delete-branch` — do this without asking first. It only lands once the required checks pass, and the owner can always stop a PR by disabling automerge or saying so before it's opened.
4. `--delete-branch` deletes the branch on merge (the repo's own `deleteBranchOnMerge` setting is `false`, so this flag — not the default — is what prevents agents from leaving abandoned branches behind).

## GitHub CLI only

Always use the `gh` CLI directly for every GitHub interaction (issues, PRs, comments, reviews, checks, runs, labels). Do not try any other GitHub integration or tool first on the assumption it might work here — it doesn't, and attempting it before falling back to `gh` wastes turns and time for no benefit.

## Repository conventions

- **XcodeGen** from `project.yml`: never hand-edit `Voxglass.xcodeproj`; run `xcodegen generate` after changing `project.yml`.
- **No GRDB.** Persistence is a hand-rolled `actor` over SQLite3 (`AppDatabase` style) with integer-numbered append-only migrations.
- **`@Observable` only**; `ObservableObject` is banned in new code and fails a CI gate.
- **`Date()` / `UUID()` only through the `Clock` / `IDGenerator` seams** in `Voxglass/Core/Production/Domain/`.
- Core code lives in `Voxglass/Core/`, iPhone UI in `Voxglass/Features/`, watch in `VoxglassWatch/`. Core stays free of StoreKit; the watch has no network-backed library service.
- Never lose a take (bytes durable before metadata mutation); `LicenseGate` appears only in the export destination picker, export runner, and Settings; validation is never gated; do not regress the consumer player, downloads, CarPlay, or local position persistence.
- Verification: `swift test` (what CI runs), `scripts/test_logic.sh`, `scripts/guard_production.sh`, `scripts/test_guards.sh` (every new gate needs an entry), `scripts/test.sh` (Swift Testing wrapper; CI runs no simulator).

## Adding a content source — privacy policy is mandatory

**Every new catalogue/content provider must update the privacy policy in the same change that adds
the source.** Do not ship a source, source menu entry, or network request without naming the provider
and what it serves in:
- `docs/privacy.html` and every localized privacy page (update `marketing/site-i18n/*.json` and run
  `scripts/build_localized_site.py`),
- the in-app About/privacy copy in `SettingsView` and its String Catalog translations.

A source is not complete until the disclosure is live. Treat a missing privacy-policy update as a
release blocker.

Direct libraries must also follow the Find contract:
- expose independent audio and text streams; a failure in one must not empty the other,
- include both streams in **All** by default,
- expose them as entries in the catalogue menu, not as a separate filter pill,
- cache and report errors per stream,
- add tests proving each stream works when the other endpoint fails.

## Physical iPhone first

- Never start, boot, build for, or run tests on an iOS or watchOS simulator unless the user explicitly asks for a simulator run.
- For device verification, use the user's connected physical iPhone or Apple Watch and the appropriate device destination.
- If the physical device is unavailable, stop and report that limitation instead of falling back to a simulator.

## Git hook timeouts

- Set the command timeout to at least **10 minutes (600 seconds)** for `git commit`; the pre-commit hook runs the host `swift test` suite only.
- Set the command timeout to about **2 minutes (120 seconds)** for `git push`; the pre-push hook runs no tests or guards (CI verifies pushed commits).

## Delivery discipline

- **Test-driven development (TDD) is our method of development:** begin every behavior change by defining its acceptance criteria in an automated test, make the new test fail for the current behavior, then implement the smallest change that makes it pass. Refactor only while the full relevant suite stays green. For UI or platform behavior that cannot be exercised reliably in an automated test, document the limitation and add the narrowest repeatable automated coverage plus a concrete device-verification step.
- **Test the requested behavior before and after implementation:** for every non-UI issue, first add or strengthen a focused automated test that fails for the reported defect, then make that same test pass with the implementation. If a behavior cannot be covered automatically, explain why in the PR and add the narrowest reliable alternative verification.
- **Perform a completion audit before committing a PR:** re-read the entire issue and compare every requirement and acceptance criterion against the actual diff and tests. Fix every gap found, then repeat the audit until no gaps remain. Do not commit, open, or update a PR while a known issue requirement is unaddressed.
- **TestFlight labels are a state machine, not human QA:** `testflight-uploaded` means Apple accepted the binary; `testflight-processing` means Apple has not finished; `ready-for-qa` means App Store Connect reports the exact build `VALID`; `testflight-distribution-confirmed` is extra group evidence; and `testflight-access-unverified` means only that the group lookup was unavailable or empty. Never add `ready-for-qa` merely because an upload command succeeded.
- **Human QA belongs on the issue:** after installing the exact version/build, record device, OS, issue-specific scenario, and pass/fail in the issue checklist. A failure starts a repair cycle and must not be hidden by TestFlight labels.

## Fast codebase search (`rg`)

- Use `rg` (ripgrep) instead of `grep` for codebase search and exploration for higher speed.
- `rg` automatically skips ignored paths, build artifacts, and binary files, avoiding long search timeouts.

## CI/CD shell portability

- CI/CD scripts must use standard Unix tools available on the selected runner image.
- Prefer portable `grep`, `find`, `sed`, and `awk` constructs for guards that run on both
  macOS and Linux unless `rg` is explicitly installed in the runner workflow.

## Long-running command handling

- The command runner may return control while a long-running `git commit`, hook, `swift test`, or
  `xcodebuild` child process is still active. Before starting another verification or commit,
  inspect `ps` for the existing process and wait for it to finish.
- Never launch a second hook or test run against the same checkout/derived-data path while the
  first is active; concurrent hooks can contend for the build database and duplicate expensive UI
  smoke tests. If an accidental duplicate was started, stop only the duplicate process and leave
  the original required verification running.

## Serialized Apple-platform builds and local tests

- Always run iPhone and Watch `xcodebuild` commands sequentially. Never background them, run them
  through `&`, or launch them from parallel tool calls: both targets share project/build state and
  concurrent builds can race on generated resources and the build database.
- `scripts/test.sh` forwards arguments to `swift test`. There are no UI test targets.
- Local logic tests use the default parallel `swift test` runner (or the repository wrapper that
  supplies it). Parallelize independent host suites for reasonable turnaround. Keep Apple-platform
  builds sequential: iPhone and Watch targets share project/build state and may
  not overlap.
- After CI is green for a pushed commit, delete only the disposable Voxglass build caches (`.build`,
  Voxglass Xcode DerivedData, and temporary Voxglass audit/export directories). Do not delete source
  files or caches belonging to other projects.

## Xcode simulator build commands (iPhone + Watch)

The `Voxglass` iPhone scheme embeds the `VoxglassWatch` app. Never pass a global
`-sdk iphonesimulator` override when building this scheme: Xcode applies it to
the Watch dependency too, which produces misleading `unable to resolve module
dependency: 'WatchKit'` and Watch `AppIcon` errors even though both are valid.

### Validation command postmortem

On 2026-09-18, validation was incorrectly run as:

```sh
xcodebuild -project Voxglass.xcodeproj -scheme Voxglass \
  -sdk iphonesimulator -configuration Debug build \
  CODE_SIGNING_ALLOWED=NO
```

That command failed in `VoxglassWatch/VoxglassWatchApp.swift` with
`Unable to resolve module dependency: 'WatchKit'`. The failure was caused by
the command, not by the Watch source: `-sdk iphonesimulator` is a global
`SDKROOT` override, while the `Voxglass` scheme has an embedded dependency
whose build settings require `watchos`. Xcode therefore attempted to compile
WatchKit code in an iOS SDK context. A successful host `swift test` does not compile the
app targets, so neither can substitute for the platform-specific build.

Apple's build guidance is to select a scheme and run destination together;
the destination determines the platform/SDK. Always inspect the scheme and
available destinations first, then use a concrete destination and no global
`-sdk` override. The correct commands for this project are the ones below.
The dedicated Watch command was verified on this machine on the same date and
completed with `** BUILD SUCCEEDED **`.

Also avoid the generic destination `generic/platform=iOS Simulator` for this
combined scheme. Its asset-thinning step has repeatedly evaluated the Watch
icon catalog as an iPhone asset catalog and reported that `AppIcon` has no
applicable content.

Use a concrete installed iPhone simulator and let Xcode choose the proper SDK
for each target:

```sh
xcodebuild \
  -scheme Voxglass \
  -destination 'platform=iOS Simulator,name=iPhone 16,OS=latest' \
  -derivedDataPath /tmp/voxglass-derived \
  build CODE_SIGNING_ALLOWED=NO
```

To verify the Watch app independently, use a concrete Watch simulator and the
Watch scheme, again without `-sdk`:

```sh
xcodebuild \
  -scheme VoxglassWatch \
  -destination 'platform=watchOS Simulator,name=Voxglass-Agent-Watch,OS=latest' \
  -derivedDataPath /tmp/voxglass-watch-derived \
  build CODE_SIGNING_ALLOWED=NO
```

Simulator names vary by machine. If a named destination is unavailable, run
`xcodebuild -showdestinations -scheme Voxglass` or
`xcodebuild -showdestinations -scheme VoxglassWatch` and use one of the exact
listed destinations. Do not work around destination failures by adding `-sdk`.

For core-only verification, prefer `swift test`; it does not build the embedded
Watch app.

## No silent/magic background work — always visible, always in the user's control

Any background or automatic behavior (importing, downloading art/models, syncing, migrating data, retrying) must tell the user what is happening in the moment it's happening, not just eventually succeed or fail silently. Concretely:

- If the UI shows a count, progress bar, or status label, it must reflect real, current work — never a number or label that looks like progress while nothing is actually advancing. When work can't proceed, say the specific reason (downloading a resource, waiting for network/power, an error) — never collapse a real blocked/waiting state into a generic in-progress label.
- Every such state must be inspectable from Settings (or the relevant status screen): what's running, why, and since when — not just a spinner.
- The user must be able to stop, pause, retry, or undo the action from the same surface that reports it — a "magic" action nothing can interrupt or reverse is not acceptable, even if it usually finishes fine.
- When adding a new automatic/background feature, design its status surface and its stop/retry control in the same change that adds the feature — not as a follow-up.

## Automatic TestFlight crash intake

`TestFlight Crash Intake` polls Apple hourly and supports manual dry-run/backfill.
Owner-authored issues are atomically held with `tracking` until usable app crash
evidence is present. Existing controlled issue intake owns repair dispatch; crash
collection never grants CI-maintenance permission or sets human QA labels. The
bootstrap floor is 2026-10-18T20:53:31Z; overlapping scans continue picking up new
and delayed reports automatically. Only sanitized app-owned stack excerpts are
published. Use `TESTFLIGHT_CRASH_INTAKE_ENABLED` and
`TESTFLIGHT_CRASH_AUTOFIX_ENABLED` to control collection and release of new
issues. Already-running repairs need the existing pipeline stop procedure.

## Translation policy

- Treat every translation supplied or requested by the user as already reviewed and approved. Do not mark it `needs_review`, require native-speaker review, or block a change/release on a separate translation-review step unless the user explicitly asks for that gate.
- New catalog entries must be populated for every supported locale with state `translated`. Audits may check missing or empty values, but must not demand `REQUIRE_REVIEWED_TRANSLATIONS=1` or describe translations as awaiting review.


## App Store submission packet (Guideline 2.1)

Guideline 2.1 “Information Needed” rejections are usually a missing submission packet, not a code failure. Before submitting any build, complete every item below and put the answers in **App Review Information → Notes** (or attach the files):

1. **Physical-device screen recording** on the latest OS. Start at app launch and show the typical user flow. If applicable, include account sign-up/login/deletion, user-generated content/reporting/blocking, and the paid-content/feature flow. A simulator recording is not a substitute for the requested physical-device recording.
2. **Purpose and target audience**: the problem the app solves and the value it provides.
3. **Setup and access instructions** for every main feature, including demo credentials, sample files, and any required pairing/import steps.
4. **External services, tools, and platforms** used for core functionality: data providers, authentication, payments, AI/LLM services, etc.
5. **Regional differences**, or an explicit confirmation that behavior is consistent in every region.
6. **Authorization for protected third-party material** if the app uses licensed content or operates in a regulated industry.

Also:
- Submit every **In-App Purchase** in the same submission as the app. The first IAP must not be left in `READY_TO_SUBMIT`; confirm the IAP item is `READY_FOR_REVIEW` and the product is `WAITING_FOR_REVIEW` after resubmitting.
- Screenshots must show the app in use (Guideline 2.3.3), not title art, a login page, or a splash screen.
- Test the exact submitted build on every supported physical device before submitting.
- Never leave a placeholder such as `[PASTE LINK HERE]` in the Notes field. Replace it with the real link/credentials before resubmitting.

Voxglass specifics:
- Public-domain audiobook player; no account/login/UGC.
- External services: LibriVox/Internet Archive (catalog/audio), Project Gutenberg/Gutendex (catalog/EPUB), Apple StoreKit (optional contribution), WatchConnectivity (watch transfer), CarPlay audio entitlement, AVSpeechSynthesizer (on-device Read with AI), Foundation Models (on-device Your reading, iOS 27+). No authentication, payment processor, ads, analytics, or third-party AI service.
- Only IAP: optional one-time $9.99 “Contribute to Development” tip; it unlocks nothing and only adds a hideable Supporter badge. All features are free.
- All audio/text is public domain (LibriVox/Project Gutenberg/Internet Archive). No protected third-party material.
