# Contributing to Claude Skydive

Start with a local sandbox change. The app is called **Claude Computer Use**. A Mac with macOS 14+, Swift 6, Swift Testing and the macOS SDK is enough. No Claude login, API key or system privacy permission is needed for development.

## First run

1. Fork or check out the source and create a short-lived branch for one change.
2. From the project root, run `scripts/claude-computer-use test` and then `scripts/claude-computer-use run`. The helper builds an ad-hoc signed app and opens a pending offline review.
3. Step through the simulated trip checklist. Pause just before the click, resume, then stop. Start a fresh run and confirm the final checklist contains the new item.
4. Find the relevant code below. Reproduce the issue with generated data, add a regression case and rerun the offline checks.

For a separate Ask First build, replace the run command with `scripts/claude-computer-use ask-first`. This leaves the regular and Dev bundles untouched. Use [ConsentFixture](Tests/ClaudeComputerUseTests/ConsentTests.swift) to inject a synthetic owner, permission probes, requests, focus checks and a clock. Never exercise a system prompt in a test. Keep the one-app prompt behind its own explicit action and require a new focus check after consent.

## Where to work

All app sources live in [Sources/ClaudeComputerUse](Sources/ClaudeComputerUse). Tests mirror the components in [Tests/ClaudeComputerUseTests](Tests/ClaudeComputerUseTests).

| Concern | Start with | Keep intact |
| --- | --- | --- |
| UI, setup and overlay | `Workspace`, `Sidebar`, `Review`, `PermissionsView`, `StatusPanel` | Target, mode, data flow and controls must remain legible at minimum size in both appearances. |
| Task lifecycle | `Console`, `Session`, `ClaudeComputerUseApp` | Bind each approval to a fresh ticket. Cancel local work on pause. Ignore late results after Stop. |
| App consent | `TargetConsentView`, `ControlServices`, `Console` | Bind requests to the selected app. Ignore stale responses and renew no approval automatically. |
| Provider protocol | `Messages`, `Action`, `Transport`, `Subscription`, `CLIProcess` | Validate the whole reply. Keep billing routes separate. Never log raw provider data or inherit API credentials into the CLI. |
| Mac input | `Live`, `WindowGuard` | Keep identity, permission, foreground, field, point and cancellation checks immediately before delivery. Refuse ambiguous targets. |
| Offline fixtures and speech | `Sandbox`, `Dictation` | Keep generated content independent of real capture and input. Keep recording optional and explicit. |

## Refresh the README screenshots

Use a logged-in Mac with a graphical session. [PreviewTests](Tests/ClaudeComputerUseTests/PreviewTests.swift) draws SwiftUI views into offscreen bitmaps at twice the layout size. The checklist is synthetic. The setup and first-send views use [ConsentFixture](Tests/ClaudeComputerUseTests/ConsentTests.swift) with a fictional editor, simulated permissions and an empty API field. This path does not read the display, request macOS consent, send input to another app or call Claude.

Run the preview suite and inspect the files listed below in `.build` before copying them. Check the initial state, singular request label, click marker, warning and final checklist. Confirm the consent sequence requires a separate focus check and the initial send button is disabled. Leave all desktop images and live previews out of the repository.

```sh
CLAUDE_COMPUTER_USE_DEMO_PREVIEWS=1 scripts/claude-computer-use test
```

After a successful run and visual review, copy only the listed examples from the project root.

```sh
cp .build/launch.png docs/start.png
cp .build/review.png docs/sandbox.png
cp .build/sandbox.png docs/welcome.png
cp .build/capture.png .build/warning.png .build/finished.png docs/
cp .build/subscription.png .build/api.png .build/voice.png docs/
cp .build/target.png .build/awaiting.png .build/access.png .build/focus.png .build/send.png docs/
python3 scripts/check-doc-pngs
```

The checker uses the Python 3 standard library. It requires all 14 walkthrough images to appear inline in the README with alt text, verifies PNG structure and chunk checksums and rejects EXIF and text chunks. Keep the README descriptions in sync with the controls.

## Before a pull request

- Follow the [verification guide](VERIFICATION.md). Include exact commands, OS and Swift versions, passed and skipped tests and any failures. For session or UI changes, run the window and preview suite. For performance claims, include the benchmark conditions and distributions on comparable builds.
- Inspect light and dark appearance, the smallest supported window and long text. Check the reading order, keyboard navigation, action labels, Pause, Resume and Stop. Say which assistive technologies you actually tried.
- Use in-memory drivers or temporary CLI fixtures. Keep fixtures deterministic. Use only generated content for visual examples. Never enable a live provider as part of a build, test or automated workflow.
- Review `git diff --check` and the staged patch. Exclude keys, environment files, customer or personal data, account identifiers, copied provider output, real screenshots and built bundles. Follow [SECURITY.md](SECURITY.md) for security concerns.

Good first contributions include a new malformed response fixture, a long-label review case or an accessibility walkthrough using the sandbox. For research reproductions, follow the [evaluation protocol](docs/EVALUATION.md) and report the unsuccessful cases too.

Contributions are distributed under the [MIT license](LICENSE). The license covers project code. Third-party services have their own terms.
