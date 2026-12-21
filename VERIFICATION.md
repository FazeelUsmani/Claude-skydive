# Verification and known gaps

**One supervised live TextEdit case passed.** The operator confirmed the result directly in TextEdit. The automated tests below exercise separate offline fixtures. They do not run Claude or measure how often a live task will succeed.

## Pointer overlay and first-run walkthrough

**Scope.** This update changes the sidebar's request count, the test harness and the illustrated documentation. The production [window guard](Sources/ClaudeComputerUse/WindowGuard.swift), input executor, approval rules, timers and permission paths are unchanged.

### What failed and what changed

- The original [overlay test](Tests/ClaudeComputerUseTests/PointerTests.swift) proceeded after one matching native hit. In a local stress run with temporary diagnostics, the second cycle failed after the panel was removed. The target’s AppKit frame still matched, but both the native hit and target metadata checks disagreed with the expected window. Another 40-cycle run observed stale ordering immediately after each panel removal and correct ordering later. These observations show why an ordering change alone is insufficient evidence of readiness. The original `pointerUnavailable` report did not record the failing condition, so its precise cause remains unknown.
- The test now centers the synthetic window at integral coordinates, disables tabbing and establishes the target alone first. At each transition, it requires two consecutive samples with matching target metadata, panel visibility and the expected native hit. A mismatch resets the sequence. A two-second setup deadline reports the stage and match flags. The production check still runs once per assertion. Pass-through must resolve to the target, an interactive overlay must produce `obscured`, and removal must restore the target.
- A deterministic regression failed against the old single-hit rule and passed with the new readiness check. A separate [sidebar regression](Tests/ClaudeComputerUseTests/SandboxTests.swift) caught the original plural at one request and verifies zero, one, two and three simulated requests plus the live budget. The first simulated reply now reads **1 simulated request**.
- The [illustrated guide](README.md) embeds the sandbox, setup and initial review views. The fictional editor, mock permissions, empty API field and simulated driver are local test fixtures. The illustrated send review stopped at zero requests and zero captures. No provider sign-in, OS permission prompt or real app control was exercised.

### Offline results on macOS 27.3 with Swift 6.4.4

| Suite | Passed | Failed | Skipped | Time excluding compilation |
| --- | ---: | ---: | ---: | ---: |
| Default | 70 | 0 | 12 | 0.430 s |
| AppKit controls and offscreen previews | 80 | 0 | 2 | 14.775 s |
| Filtered review expiry | 1 | 0 | 0 | 120.178 s |
| Filtered release benchmark | 1 | 0 | 0 | 1.803 s |

The [four runs](#reproduce-locally) covered 82 distinct test functions. The timer test first observed the warning at 90.107 s and expiry at 120.117 s. In 30 release samples after three warm-ups, the eight-step scripted task took 10.502 ms p50 and 11.329 ms p95. A 2040 × 1448 review redraw took 32.286 ms p50 and 34.398 ms p95. See the [benchmark method](#earlier-review-timer-performance) for scope.

Two additional runs of the control and preview suite each passed 80 tests with two opt-in skips, in 14.878 s and 14.367 s. All three runs covered 14 background-control cases across the main window and floating panel. The [screenshot command](CONTRIBUTING.md#refresh-the-readme-screenshots) separately passed 71 tests with 11 skips and reproduced all 14 PNGs byte for byte on this Mac. The checker rejected a link-only example, missing alt text, a missing image, four prohibited metadata samples and six malformed PNGs.

The isolated release passed plist lint and strict ad-hoc signature verification. The prior authorized bundles retained their signatures and file hashes. No permission changes, real desktop captures or live requests were part of this run. We did not retest the live TextEdit path, OS consent dialogs, speech recognition or other macOS versions.

The native overlay test passed 50 consecutive repetitions in 15.214 s with first-failure stopping. Each repetition created its own synthetic window and panel. To reproduce on this Command Line Tools setup, leave the temporary windows undisturbed and run the following from the checkout.

```sh
SWIFT_EXEC_MANIFEST="$PWD/scripts/manifest-compiler" CLAUDE_COMPUTER_USE_CONTROL_TESTS=1 \
  swift test --manifest-cache local --disable-xctest --no-parallel \
  --filter passThroughAndInteractiveOverlaysAtReviewedPoint \
  --maximum-repetitions 50 --repeat-until fail
```

The native test still depends on an active graphical session. A real obstruction, a Space change or unavailable metadata can still cause a failure. These results do not establish reliability for arbitrary third-party windows or live input.

## First run from public GitHub

On an Apple silicon Mac running macOS 27.3 with Apple Command Line Tools and Swift 6.4.4 already installed, we checked out public `main` at `8e23041`. The GitHub ZIP matched all 51 tracked files byte for byte. The public README and both linked PNGs also matched the checkout by SHA-256. The old click screenshot omitted the timer. The start screenshot showed the idle sandbox, which differs from the launcher's first review. The [updated examples](README.md#try-a-task-without-an-account) use offscreen SwiftUI views and synthetic content.

| First-run check | Result |
| --- | --- |
| Fresh clone, `scripts/claude-computer-use run` | Built in 38.82 s and opened the offline demo. |
| Extracted ZIP, `./Build and Run.command` from a path containing spaces | Built in 37.84 s and opened the app. The script ran from the shell. Finder double-click and browser quarantine behavior remain untested. |
| Both bundles | Property lists and strict ad-hoc signatures verified. The linker warned about two optional toolchain search paths. Times above are single Swift build reports. |
| Packaged sandbox, through the macOS accessibility interface | **Continue reviewing** restored 120 seconds with zero simulated requests. Pause hid approval and Resume returned to the pending capture. Eight approvals reached **Finished**, three simulated requests and the simulator’s confirmation that it added “Pack for the coast”. |
| Restart and Stop | **New task → Start demo** returned to zero requests. Stop during capture review removed the approval and preview and reported **Stopped**. The sidebar used the plural for one simulated request. The current revision corrects it. |

No privacy settings changed, no desktop content was captured and no Claude request was made. We did not test installation on a Mac without developer tools, moving the app to Applications, other OS versions, spoken VoiceOver or keyboard-only navigation.

The unmodified checkout passed 79 distinct offline test functions across the [four runs](#reproduce-locally). The default run passed 68 and skipped 11. The control and preview run passed 77 and skipped two. All 14 background control cases passed within one parameterized test. The two filtered runs covered real-time expiry and the release benchmark. The warning first appeared at 90.120 s and expiry at 120.126 s. Using the [benchmark method](#earlier-review-timer-performance), the sandbox measured 11.148 ms p50 and 15.241 ms p95. Redrawing a 2040 × 1448 review bitmap took 33.686 ms p50 and 46.848 ms p95.

The [new compact walkthrough](Tests/ClaudeComputerUseTests/AccessibilityTests.swift) exercises all eight approvals at 760 × 540 points, clicks the approval area while paused, resumes, starts again and stops with an image pending. The [preview test](Tests/ClaudeComputerUseTests/PreviewTests.swift) verifies the launch, click, warning and finished states and decodes the generated PNGs to check dimensions. At the time, the [PNG checker](scripts/check-doc-pngs) required four documentation images and rejected EXIF and text chunks.

**Intermittent result.** One repeat of the expanded UI suite failed in `passThroughAndInteractiveOverlaysAtReviewedPoint` with `pointerUnavailable`. The original failure did not identify which window check failed. Five isolated reruns passed. Three full diagnostic reruns found the expected native hits and matching synthetic target metadata. Temporary diagnostics were removed. The [subsequent investigation](#pointer-overlay-and-first-run-walkthrough) covers the updated fixture and remaining uncertainty.

### Final offline rerun with the new walkthrough

| Suite | Passed | Failed | Skipped | Test time |
| --- | ---: | ---: | ---: | ---: |
| Default | 68 | 0 | 12 | 0.411 s |
| Controls and previews | 78 | 0 | 2 | 13.136 s |
| Filtered review expiry | 1 | 0 | 0 | 120.160 s |
| Filtered release benchmark | 1 | 0 | 0 | 2.031 s |

All 80 distinct functions passed across these runs, including the overlay check. The warning and stop were first observed at 90.120 s and 120.087 s. The eight-step sandbox took 11.893 ms p50 and 13.973 ms p95 across 30 timed iterations after three warm-ups. This measures immediate scripted approvals and excludes human review and provider latency.

The [preview regeneration command](CONTRIBUTING.md#refresh-the-readme-screenshots) separately passed 69 tests and skipped 11. It reproduced all four PNGs byte for byte on this Mac. Each contained only IHDR, sRGB, IDAT and IEND chunks. The checker rejected four forbidden metadata samples and six malformed PNGs in memory.

## Live result reported by the operator

The operator used the Ask First build from local development revision `8e421fc` on macOS 27.3. The tested Git tree for `Sources` starts with `65afee6f7c22`, which can be checked with `git rev-parse b67b655:Sources` in a full clone. The live run used a real unsaved TextEdit document with synthetic content. The documentation images are generated sandbox examples. No live screenshots or provider transcripts are included.

| Step | Observed outcome |
| --- | --- |
| Scope | Screen Recording was enabled. Control was scoped to TextEdit with **Ask First**. The selected document was empty. |
| Permission and focus | The app reported access detected. The operator then ran **Check focus** and received local verification. |
| Reviewed click | The operator approved the click at image pixel (290, 250). The selected window came to the front. This observation alone cannot establish the exact caret position. |
| Reviewed typing | The approved 26-character string was `Hello from Claude Skydive.`, including the period. The operator saw that exact sentence in the live document and in the local preview taken after typing. |
| Completion | Claude finished after six requests counted by the app. The operator reviewed the steps and independently checked the visible result. |

**Data sent.** The operator individually reviewed three distinct captures of the test document and sent them to Anthropic. Follow-ups can include previously approved images again, so the number of image transmissions may exceed three. No independent count of transmissions, provider operations or charges was available. See how the [message history](Sources/ClaudeComputerUse/Messages.swift) and [Claude Code adapter](Sources/ClaudeComputerUse/Subscription.swift) include earlier images.

**Permission uncertainty.** A separate macOS prompt about bypassing the system picker for direct screen and audio access disappeared during user interaction. Its exact choice was not observed. This run cannot establish whether that option was granted, denied or necessary. It also does not establish how long the TextEdit grant lasts.

## Earlier live attempts

- Two earlier attempts reached a proposed typing step and stopped at a window check before text entry. A later trial passed focus verification but blocked a click at (290, 200). See the [pointer investigation](#earlier-pointer-diagnosis-and-regression-run) and [earlier diagnostic details](#earlier-live-diagnostic-details).
- Earlier runs also stopped while awaiting review of a local preview. The two-minute safety timeout was a plausible explanation. The older UI did not preserve a distinct reason, so the cause of each stop remains uncertain.
- The preceding Dev build could report general control access while a TextEdit-specific check returned “Ask every time”. Its check did not request scoped consent. The Ask First revision adds that explicit step and still requires a fresh focus check.

## Ask First offline verification

We repeated the checks from a clean export of the tested source before publication. The counts were the same on both runs. Durations exclude compilation.

| Offline suite | Passed per run | Failed | Skipped | Initial | Clean export |
| --- | ---: | ---: | ---: | ---: | ---: |
| Default | 68 | 0 | 11 | 0.476 s | 0.497 s |
| AppKit controls and detached synthetic renders | 77 | 0 | 2 | 11.167 s | 11.432 s |
| Filtered real-time review expiry | 1 | 0 | 0 | 120.193 s | 120.177 s |
| Filtered release benchmark | 1 | 0 | 0 | 1.987 s | 1.879 s |

All 79 distinct test functions passed across the four commands. The 77 include the default suite, 12 consent tests, the new accessibility test and the 14 existing background-control cases within one parameterized test. The two filtered runs cover the opt-in tests skipped in that suite. The two-minute review regression first observed its warning at 90.098 s and expiry at 120.118 s initially, then at 90.096 s and 120.116 s in the clean export. The separate 60-second permission deadline used injected time.

Using the [benchmark method below](#earlier-review-timer-performance), the eight-step sandbox measured 11.313 ms p50 and 11.799 ms p95 initially, then 11.175 ms p50 and 12.913 ms p95 in the clean export. A detached review redraw measured 35.269 ms p50 and 37.950 ms p95 initially, then 33.298 ms p50 and 36.492 ms p95. These measurements exclude OS consent and provider latency.

The arm64 Ask First bundle passed plist lint and strict ad-hoc signature verification with identifier `local.claudecomputeruse.desktop.askfirst`. The existing Dev and regular build signatures, file hashes, sizes, modification times and inodes matched their baselines. The offline checks did not launch the packaged app. The operator ran the live test separately. The linker reported the same two optional Command Line Tools search paths noted below.

The [permission adapter](Sources/ClaudeComputerUse/ControlServices.swift) sends a prompt option only for an explicit request with the selected bundle identifier. It rejects missing IDs, wildcards and the all-applications identifier. The synchronous return of a prompt cannot authorize focus or work.

The [controller](Sources/ClaudeComputerUse/Console.swift) checks permission without prompting on a one-second timer and on refresh. During the 60-second wait it reads window metadata only. It does not activate the app, take an image or send a request. There is no reliable denial callback in the Boolean trust check. **Check decision** ends the wait with either a fresh focus requirement or an unconfirmed status. A cancelled or expired wait cannot dismiss an OS dialog or revoke a grant. Late results cannot start work.

On the macOS 27.3 reference system, the [injected tests](Tests/ClaudeComputerUseTests/ConsentTests.swift) used synthetic application identities, an adjustable clock and a mock permission service. They exercised single-target option dictionaries, repeated presses, existing access, unsupported requests, denial or dismissal, cancellation, deadline crossing, refreshed lists, switching away and back, stale focus completions, screen access loss, changed owners and windows, and revocation during review. The mock checks confirmed that permission alone does not enable a task or pointer check. A failed point check invalidates earlier focus verification.

The [AppKit test](Tests/ClaudeComputerUseTests/AccessibilityTests.swift) initially failed to find the new request button. It then exercised the native Press action on **Request access**, **Cancel wait**, **Check decision** and **Check focus** in a 760 × 540 workspace. It checked button roles, names, bounds, wait status, removal of focus controls during the wait, and zero automatic focus checks. These in-process actions used generated data. The test did not exercise the system permission dialog, live TextEdit, VoiceOver speech or physical keyboard navigation.

To reproduce, use the [offline test commands](#reproduce-locally). Packaging is optional. The following command builds the Ask First variant without replacing the regular or Dev copies. Run it in a separate checkout if preserving an existing Ask First build.

```sh
scripts/claude-computer-use ask-first
codesign --verify --strict --verbose=2 ".build/Claude Computer Use Ask First.app"
```

**Remaining consent checks.** A future, separately authorized test could check dismissal, denial, revocation and grant lifetime using a blank TextEdit document. Record the exact macOS prompt and observed choice in sanitized text. Stop on any unexpected scope. These checks need no provider request, image transfer or typing.

## Earlier review timer and approval regression

| Offline run | Passed | Failed | Skipped | Test time |
| --- | ---: | ---: | ---: | ---: |
| Default | 56 | 0 | 10 | 0.410 s |
| With AppKit controls and synthetic renders | 64 | 0 | 2 | 10.159 s |
| Repeat with controls and renders | 64 | 0 | 2 | 10.030 s |
| Filtered two-minute timer check | 1 | 0 | 0 | 120.189 s |
| Filtered release benchmark | 1 | 0 | 0 | 1.771 s |

Counts use individual Swift Testing records and exclude compilation. The larger runs repeat the default checks. The two filtered runs cover the two opt-in tests skipped by the window runs.

- The injected clock showed 31 seconds left at 89.999 seconds and a warning at 90 seconds. A preview awaiting upload stayed available at 119 seconds. At 120 and 121 seconds the session was stopped, the preview was gone and the old approval was invalid. Manual stop retained its own reason. Neither path sent the pending image.
- **Continue reviewing** reset the timer and invalidated the old confirmation without adding a request or executing a proposed input. Tests rejected late renewals, approvals and resumes even before a scheduled tick. Pause kept counting. Expiry cancelled a suspended input, prevented a delayed preflight from sending and ignored a late reply.
- The real-time check first observed the warning after **90.134 s** and the timeout after **120.127 s**. The session still had one simulated request and one generated frame in its counters. Its image and decoded preview had been cleared. These are observations from one run.
- At 760 × 540 points the new button had a native button role, label, help and a working accessibility Press action. The live review UI with a sandbox driver required a new checkbox confirmation and separate upload action after extension or pause/resume. All 14 background control cases passed. Ten detached synthetic renders passed size checks. The compact dark warning and light timeout layouts were inspected visually. Spoken VoiceOver output and full keyboard navigation remain unverified.

Early checks exposed an inaccessible button and a display that constrained larger test windows. The button now sends its native action directly. The resize fixture allows the requested size even on a smaller display. One parallel window run failed with an obscured pointer target. The specific covering window was not identified. The helper now serializes AppKit suites to isolate window ordering. The focused rerun and both complete reruns passed with the production pointer guard unchanged.

The separate Dev bundle passed plist and strict ad-hoc signature checks. The previously authorized bundle retained its code identity and all file hashes. Neither app was launched for these checks. There was no real capture, external input, permission change or provider request.

### Reproduce the timer check

Run the default and AppKit suites below. The optional wall-clock check needs a logged-in Mac and takes two minutes. It hosts the workspace in a hidden test window and polls the session every 50 ms. A generated checklist waits for upload review. The test never presses an approval after that point.

```sh
CLAUDE_COMPUTER_USE_WALL_CLOCK=1 scripts/claude-computer-use test
scripts/claude-computer-use dev
codesign --verify --strict --verbose=2 ".build/Claude Computer Use Dev.app"
```

The regular [deadline tests](Tests/ClaudeComputerUseTests/SessionTests.swift) inject monotonic time so exact boundary checks do not depend on scheduler timing. The UI refreshes once per second. A late timer tick can delay the visible change. Approval, resume and extension check actual elapsed time before renewing the deadline.

The command above also runs the default suite. To isolate the timer on a toolchain with a working SwiftPM manifest, use `CLAUDE_COMPUTER_USE_WALL_CLOCK=1 swift test --manifest-cache local --disable-xctest --filter automaticReviewTimeout`. The development command builds only the Dev app bundle with ID `local.claudecomputeruse.desktop.development`. No live authorization is needed for these checks.

## Earlier pointer diagnosis and regression run

In an earlier trial with a blank TextEdit document, **Check focus** passed after the operator renewed access. The operator shared one approved blank preview and reviewed a click at image pixel (290, 200). The previous guard activated TextEdit and blocked the click. No text was entered. The error identified the final hit-window check. The app did not record the actual covering window, so its identity at that instant remains unknown.

In a local AppKit probe at the same offset, four other window rectangles contained the test point ahead of the target, including three display-sized rectangles. The native mouse-down hit was the target. A rectangle can cover the point while its window ignores mouse events. The old guard failed both positive assertions in a regression using a mouse-ignoring panel and then removing it. A transparent panel accepting clicks correctly obstructed the target.

The revised guard converts Quartz screen points to AppKit coordinates using the primary display. It asks AppKit for the native hit without excluding any windows. It requires the selected window number, verifies that window’s current owner, visibility, layer, nonzero alpha and exact bounds, and rejects unknown or off-display results. Input still requires the original per-action approval, foreground, accessibility focus, modifier and cancellation checks. **Check focus** covers keyboard focus. **Check point** uses the pointer preflight without posting events. Neither preflight authorizes input.

```sh
scripts/claude-computer-use test
CLAUDE_COMPUTER_USE_CONTROL_TESTS=1 scripts/claude-computer-use test
python3 scripts/check-doc-pngs
```

| Pointer regression run | Passed | Failed | Skipped |
| --- | ---: | ---: | ---: |
| Default | 47 | 0 | 8 |
| With AppKit controls, including all 14 first-click cases | 53 | 0 | 2 |
| Pointer suite repeated five times | 5 each run | 0 | 0 |

The control run repeats the default suite. The preview renderer and performance benchmark were left off for this diagnostic. The pointer suite covers the native panel transition, invalid or stale metadata, wrong and unavailable hits, image pixel validation, scaling and simulated secondary display offsets. No real capture, provider request or cross-process input ran during those checks. The two documentation PNGs at the time passed the strict check. A separate clean source export built successfully and passed plist lint and strict ad-hoc signature verification.

For a separately authorized live check, select an empty, stationary TextEdit window in the corrected build. Verify existing grants first. Run **Check focus**, then **Check pointer location → Check point** for (290, 200) if within range. Expect the exact point to be verified with no input. Stop on any mismatch. Any subsequent real click, screenshot sharing or typing trial needs separate authorization. Replacing an ad-hoc build can invalidate the existing grants.

## Reproduce locally

Run `python3 scripts/check-doc-pngs` to verify the documentation images offline with Python 3’s standard library. The check validates PNG chunk framing and CRCs and rejects every EXIF or text chunk, including dimensions-only EXIF. Run it after updating any [generated example](CONTRIBUTING.md#refresh-the-readme-screenshots).

The reference system ran macOS 27.3 on Apple silicon with Swift 6.4.4, Swift Testing 2503 and Apple Command Line Tools. The deployment target is macOS 14. These commands use local fixtures and Apple frameworks. They require no third-party downloads, credentials, privacy grants or provider requests.

```sh
scripts/claude-computer-use test
CLAUDE_COMPUTER_USE_CONTROL_TESTS=1 CLAUDE_COMPUTER_USE_DEMO_PREVIEWS=1 scripts/claude-computer-use test
CLAUDE_COMPUTER_USE_WALL_CLOCK=1 scripts/claude-computer-use test
scripts/claude-computer-use benchmark
```

The last three commands need a logged-in graphical session. Leave the temporary windows inactive. Mouse events stay within the test process. Keyboard events go directly to a test text view. Offscreen SwiftUI surfaces render generated data to PNGs under `.build/`. No test captures the display or sends global input. The third command also repeats the default tests. The table reports the isolated [two-minute timer check](#reproduce-the-timer-check).

## Earlier UI and benchmark baseline

Swift Testing included skipped tests in the run headline. The counts below use the individual pass and skip records. The second run repeats the headless tests. Times exclude compilation.

| Run | Passed | Failed | Skipped | Test time |
| --- | ---: | ---: | ---: | ---: |
| Default offline | 43 | 0 | 7 | 0.387 s |
| Offline with controls and renders | 49 | 0 | 1 | 7.147 s |
| Filtered release benchmark | 1 | 0 | 0 | 2.042 s |

Six extra tests exercise AppKit, controls and rendering. The benchmark is the only test skipped by the second run. The release build, plist lint and strict ad-hoc signature verification passed. The bundle, executable and display name are **Claude Computer Use**. The bundle ID is `local.claudecomputeruse.desktop`.

A separate clean export of the same source, tests, resources and build scripts passed the default suite again (43 passed, 7 skipped), built the release app from scratch and passed strict signature verification.

On this Mac, a stale private Swift 5.10 PackageDescription interface sat beside Swift 6. The helper uses a matching public manifest interface under `.build` when it detects this combination. Raw SwiftPM invocations can fail here. No toolchain files changed. The linker warned about two missing optional Command Line Tools search directories (`usr/lib` and `Library/Frameworks`). Linking succeeded.

### What passed

- **Sandbox.** The run began with zero requests and captures. Eight approvals completed three simulated replies, two distinct 800 × 480 PNGs, a click, a typed checklist item and Return. New task reset the workspace. Stop discarded the session preview.
- **Approval and interruption.** The tests rejected stale and duplicate approvals, invalidated confirmation on immediate pause/resume, cancelled pending input and prevented sends during suspended account checks. Late replies could not revive a stopped session. A dispatched request could finish after resuming without starting a duplicate. Idle expiry, request limits, upload separation and failure cleanup passed.
- **Parsing and transport.** Fixtures covered the API request and ordered result IDs, coordinate conversion, invalid input, unknown tools, replay, invalid batch tails, blind input, empty and oversized image buffers, HTTP error and redirect status handling. CLI fixtures covered explicit plans, isolated flags, standard input, image blocks, usage notices, unexpected replies, termination, early pipe closure and bounded output. These runs used a mock CLI.
- **Target and keyboard.** Synthetic records covered identity, PID, visibility, frame changes, mismatched focus, obstruction, inconsistent metadata, activation delay, interruption, timeout and cancellation. One real AppKit window belonging to the test process supplied Window Server metadata. Generated key pairs round-tripped the intended UTF-16 text. A hidden in-process `NSTextView` received the exact 18-character sentence and a longer line containing an emoji and accented text. This bypasses OS event posting and cross-app permission enforcement.
- **Access gates.** Simulated permission combinations covered screen, control, provider and optional voice readiness. Missing target selection blocked the start and the focus check. No microphone or recognition session ran.
- **UI.** A mock driver backed the real live review checkbox and button. A new ticket required fresh confirmation. Window tests clicked Pause and Resume at 760 × 540, 960 × 660 and 1280 × 800 points, then Stop at the largest size. Eight detached renders covered start, compact, review, small review, paused, finished and both live setup routes. Dimensions and nontrivial PNG sizes were asserted. Light and dark samples were also inspected visually.
- **Running app.** A separate sandbox walkthrough used the running app’s accessibility tree. The named target, state, privacy notice and controls were exposed. Pause hid approval, Resume restored the pending click, the checklist finished and a separate Stop ended a run. The setup pane and New task were exercised. This was a functional check of accessible controls. An early detached-host probe failed to expose SwiftUI children, so the automated control tests use in-window events.

### First click while another app has focus

The parameterized test counts as one test and runs **14 cases**. It checks that the window is visible and non-key, the test app is inactive and the hit view accepts first mouse. One synthetic mouse-down/up pair must cause the expected state change and invalidate the old approval. The overlay remains nonactivating. The main window uses the whole workspace during review and the shared control row in a test host while waiting for a mock reply.

| Condition | Main window | Floating panel |
| --- | --- | --- |
| Review pending | Pause, Resume, Stop passed | Pause, Resume, Stop passed |
| Paused review | Stop passed | Stop passed |
| Request in flight | Pause, Resume, Stop passed | Pause, Resume, Stop passed |

This checks event handling in AppKit. A physical mouse, alternate pointing devices and other OS versions still need manual coverage.

## Earlier review timer performance

[BenchmarkTests](Tests/ClaudeComputerUseTests/BenchmarkTests.swift) runs on the main actor in a release build. Each operation used three warm-up iterations followed by 30 timed samples. The test uses `ContinuousClock` and nearest-rank percentiles. It checks completion and two frames for every sandbox iteration. Results are milliseconds per row on this machine.

| Operation | Review timer p50 | Review timer p95 |
| --- | ---: | ---: |
| Redraw review to a cached bitmap, 1020 × 724 points at 2040 × 1448 pixels | 34.341 | 40.829 |
| Parse and bounds-check 1,000 synthetic left-click actions | 0.434 | 0.509 |
| Pause and resume a fresh session, state changes only | 0.004 | 0.005 |
| Run the eight-step sandbox with two PNGs and immediate approvals | 11.268 | 13.603 |

The bitmap path measures a detached SwiftUI host drawing into memory. It cannot predict interactive frame rate. The state timing excludes drawing and event delivery. The sandbox timing excludes human review, network and model inference. No speedup, latency guarantee or cross-machine comparison is implied.

## Earlier live diagnostic details

An earlier, separately authorized check used Claude Code 2.1.352 with an existing Max account and no API key. The first text-only request produced a capture proposal. Omitting the local username had caused a signed-out result. The restricted child environment now includes the username and excludes inherited API credentials. The parser accepts the observed usage notice while still validating the final action.

In the first two attempts, two separately approved **blank** 656 × 422 TextEdit window images were each sent once. Neither was repeated. Claude proposed the expected short line twice. The previous executor stopped both attempts at a generic window check before posting input. Neither attempt produced a typed result to share.

A local AppKit reproduction showed that a newly ordered test window could initially lack a Window Server record. The previous executor used a fixed 350 ms wait and one generic window error. That error cannot establish the exact cause of either live failure. The revised path checks target-specific access where the SDK supports it, yields focus once and waits for two consecutive foreground and metadata samples, at most 24 polls spaced 50 ms apart. It rechecks window identity and geometry, accessibility focus, hit window and input state before posting. Missing owner or bounds metadata in the relevant records failed two new expectations initially. Both now fail closed. **Check focus** exercises the keyboard preflight without capturing, sharing or posting input.

## Remaining uncertainty

The successful run covers one supervised TextEdit workflow with one synthetic sentence. Repeatability, other applications, other click targets, permission persistence, billing, live API-key mode, other CLI versions and plans, dictation, other display scales and other macOS releases remain unverified. A full VoiceOver, keyboard-only, contrast and assistive-device audit is outstanding. This evidence cannot establish a success rate or general safety guarantee.

A future live trial requires separate consent. Use an isolated account and blank document. Verify the exact bundle, target-specific access and local **Check focus** result first. Review each image and each possible repeat separately. If blocked, record the failure category and stop. Never loosen identity checks to obtain a successful run.
