# MacMusicPlayer agent guide

MacMusicPlayer is a minimal macOS menu bar music player. Run `make help` for targets; `swift test` runs the unit tests and `make build` builds the app bundle.

## Product invariants

These are owner decisions, not implementation details. Do not change them, and do not add a setting, fallback, or "recovery" path that bypasses them. Propose a change to the owner instead.

- **Menu bar only, never a Dock app.** `MacMusicPlayer/Info.plist` keeps `LSUIElement=true`, and no code calls `setActivationPolicy` or `TransformProcessType`. This holds in every state, including when the menu bar icon is hidden: opening the app again from Spotlight or Finder shows the song picker, and that entry point is enough. `make menubar-guard` enforces this, and `make build` runs it.
- **Minimal surface.** Do not add UI, windows, or settings that the owner did not ask for. Playback volume follows the system volume; the app has no volume control.

## Lessons

At task start, read this section and apply the lessons relevant to the affected workflow when choosing the implementation and acceptance checks. Verify their evidence against current code and the owner's requirements before relying on them. Current code establishes behavior; owner requirements establish the target. When either contradicts a lesson, investigate and correct the lesson instead of preserving an obsolete rule.

Keep repository lessons in this repository during the trial; promotion to global agent guidance is a separate owner decision.

### Update procedure

Every retrospective that identifies a confirmed problem must decide before handoff whether the problem needs a lesson. This applies to fixed and deferred problems found during debugging, reviews, failed verification, delivery, and owner corrections, including workflows provided by external skills.

Record a lesson when the problem remains unresolved, or when its cause can recur in future changes and no test or guard, such as `make menubar-guard`, fails when it recurs. When a check can catch the cause, prefer adding the check over writing a lesson. A one-off mistake fixed in place needs no entry.

- When the bar above requires a lesson, find the existing lesson for the same cause and update it. Add an entry only when the cause is new; do not append duplicate rules or a running session log.
- Record the observed failure and its evidence. If the cause is unknown, say so and name the next check; do not promote a suspected cause into a rule.
- State when the lesson applies, the action that prevents recurrence, and how to verify that action. Separate a proposed action from an implemented and verified correction.
- Keep unresolved problems visible with the consequence and a follow-up issue or concrete next check. Recording a problem does not fix it or authorize deferral.
- Preserve task authority: read-only reviewers return a proposed entry and evidence to the authorized writer. If no authorized writer is available, include the pending update in the handoff. Never write secrets or private conversation content into this file.
- At handoff, link the changed entry. If nothing changed, state that no confirmed problem was found, that an existing lesson already covers it, or that the problem does not need a lesson and why; report any pending update separately.

### Entry format

Use a short, descriptive heading and these fields. Evidence should use repository paths and symbols, commit or issue links, or an executed command with its observed result.

```text
### <Lesson title>

- Applies to: <workflow and triggering condition>
- Problem: <observed failure and consequence>
- Cause: <confirmed cause, or unknown with the next check>
- Action: <concrete prevention or correction; proposed or implemented>
- Evidence: <inspectable source for the failure and correction>
- Verification: <acceptance check and actual result; name anything unverified>
- Follow-up: <unresolved consequence and issue or next check, or none>
```

### Coordinate picker and download window transitions in AppDelegate

- Applies to: Changes that open the song picker or download window.
- Problem: Opening either window without coordinating the other allowed the song picker and download window to remain visible together.
- Cause: The two window entrypoints did not transition the other window's lifecycle or visibility.
- Action: Implemented in `AppDelegate`: `showDownloadWindow()` closes the picker before showing downloads; `showSongPickerWindow()` hides downloads before showing the picker. Preserve this coordination at the shared entrypoints. Hiding the download window preserves its background work; closing the picker lets `windowWillClose` release the picker reference.
- Evidence: [Fix in PR #92](https://github.com/samzong/MacMusicPlayer/pull/92), commit `9b1ec077419dc7e2e72ea92cb68bf3477af0f501`; `MacMusicPlayer/AppDelegate.swift`, `showDownloadWindow()`, `showSongPickerWindow()`, and `windowWillClose(_:)`.
- Verification: Open the picker, open downloads, then reopen the picker; check that only the requested window is visible and an active download continues. PR #92 ran an AppKit probe of both transitions that fails on the base commit and passes on the fix; the installed app with an active download is unverified.
- Follow-up: Rerun the interactive sequence when changing either window transition; source inspection alone does not verify AppKit runtime behavior. Committing an AppKit probe of both transitions as a test would replace this lesson.

### Preserve published tags during version repair

- Applies to: Release metadata repairs when published tags disagree with tracked `Info.plist` values.
- Problem: `v0.6.0` contains `CFBundleShortVersionString=1.0.0`. The version audit reads the tagged file, so correcting the current file cannot clear that historical finding.
- Cause: The release workflow did not compare the tag core with the tracked version before building the app.
- Action: Implemented a first-step SemVer and tracked version gate in `.github/workflows/release.yml`. Keep published tags unchanged and distinguish historical findings from current workflow failures.
- Evidence: `git show v0.6.0:MacMusicPlayer/Info.plist`; issue #97; the `Verify SemVer tag and tracked Info.plist` release step.
- Verification: The corrected workflow rejected malformed tags and a mismatched plist. Channel and DMG path probes detected injected faults. The audit reports both workflow checks as `match`, with only historical tag parity unresolved.
- Follow-up: At the next separately authorized release, commit matching version metadata before tagging, then rerun the version audit. Do not move `v0.6.0` to clear the finding.

### Check app resources away from the build directory

- Applies to: Changes to SwiftPM resources or the app bundle layout.
- Problem: The menu bar could crash at startup after the app left the build machine.
- Cause: The native SwiftPM builder looked for the resource bundle at the app root or in the build directory. The Makefile put it in `Contents/Resources`.
- Action: The Makefile copies the menu bar images into `Contents/Resources`. The packaged app uses `Bundle.main`. Direct SwiftPM runs use `Bundle.module`.
- Evidence: In [PR #100](https://github.com/samzong/MacMusicPlayer/pull/100), an AppKit probe of `StatusMenuController.updateStatusBarIcon()` exited with status 133 at `f4b61f3` after the build directory moved.
- Verification: Copy the app outside the build directory and move that directory out of reach. The probe loaded both resolutions and both playback states with the native and Swift Build backends after the fix.
- Follow-up: Repeat this check when changing resource lookup. Packaging alone cannot detect a dependency on the build directory.

### Preserve the selected song when playback changes

- Applies to: Song picker filtering and playback notifications.
- Problem: On a 5,000-song library, playback changes repeated the search. A trial that only called `reloadData()` lost the keyboard selection.
- Cause: Playback notifications called `filterTracks`. Reloading the table without restoring the selected track left no selected row.
- Action: Reuse the filtered rows for playback changes. Pass the selected track ID to `reloadTracks(selectedID:)` before the table reloads.
- Evidence: On `1cf5bc8`, `sample` showed `filterTracks` under `synchronizeLibrary`. The trial returned an empty `AXSelectedRows` after Next, Pause, and Play.
- Verification: The [picker playback sequence](docs/user-operation-paths.md) kept Song 0498 selected while Song 4981 played. The Down key then selected Song 1498.
- Follow-up: Repeat the sequence when the picker changes. The unit tests do not exercise AppKit selection.
