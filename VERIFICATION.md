# Offline verification

The reference machine ran macOS 27.3 (26C62) on Apple silicon with Swift 6.4.4, Swift Testing 2503 and the Apple Command Line Tools SDK. The deployment target is macOS 14. No package downloads, login, API key or macOS privacy grants are needed for these tests.

## Reproduce

From the repository root on a logged-in Mac, run the following.

```sh
CLAUDE_COMPUTER_USE_DEMO_PREVIEWS=1 CLAUDE_COMPUTER_USE_CONTROL_TESTS=1 scripts/claude-computer-use test
scripts/claude-computer-use build
codesign --verify --strict --verbose=2 ".build/Claude Computer Use.app"
open ".build/Claude Computer Use.app" --args --sandbox-demo
```

Omit both environment flags for headless checks. The preview flag renders detached SwiftUI views with default values and generated content into `.build/` as `sandbox.png`, `review.png`, `setup.png` and `api-setup.png`. The README uses the review rendering. The render test never reads a display.

The controls flag opens temporary AppKit windows. Leave them inactive. The test checks that each window is visible and non-key, its application is inactive and the hit view accepts the first mouse event. It sends exactly one synthetic mouse-down and mouse-up pair to the test window. No global input events or Accessibility grants are involved. The main-window tests use the full workspace for pending review and the same control row in a test host for delayed replies. The overlay tests use the production nonactivating panel.

## Observed results

Swift Testing reported **32 tests in 8 suites passed** with both flags enabled. One parameterized test covers all 14 combinations below.

| First click | Main window | Floating panel |
| --- | --- | --- |
| Pause during review | Passed | Passed |
| Resume during review | Passed | Passed |
| Stop during review | Passed | Passed |
| Stop while paused | Passed | Passed |
| Pause during a pending request | Passed | Passed |
| Resume during a pending request | Passed | Passed |
| Stop during a pending request | Passed | Passed |

- A destructive SwiftUI Stop button previously rejected the first mouse in the main window. The standard red control now accepts it on both surfaces. The pending image and action clear and old approvals cannot run.
- Resume was disabled until a dispatched request finished. It now responds immediately. A delayed reply can return for review without repeating the send or approving input. Pausing and resuming before dispatch or during account verification invalidates the pending send.
- A separate local focus-change check activated a second temporary test app. It kept focus across one simulated Pause click and one Resume click on both surfaces. The panel also passed while a mock reply was in flight. Stop cancelled that pending task.
- The sandbox launched at zero requests and zero captures. The full checklist edit completed with three simulated replies and two distinct 800 × 480 synthetic PNGs. Capture, upload, click, typing, Return and verification were separately approved. The checks also covered stop before upload, stop from pause, stale approvals, late replies and idle expiry.
- API fixtures checked the endpoint, beta header, model tool schema, ordered result IDs, PNG encoding, failed HTTP status handling, validation, replay rejection, coordinate conversion, Unicode event chunks, movement and obstruction checks, and the turn limit.
- Temporary local CLI fixtures exercised plan detection, provider separation, restricted flags, standard input, image blocks, malformed proposals, unsupported tools, cancellation, closed pipes and output limits. They used invented status values and local scripts. The actual Claude Code CLI was checked only for installation and help options with networking blocked.
- Release compilation succeeded. The plist passed lint and the bundle passed strict ad-hoc signature verification. The display name, bundle name and executable all read `Claude Computer Use`. The identifier is `local.claudecomputeruse.desktop`.

On this machine the Command Line Tools included a stale private Swift 5.10 PackageDescription interface alongside Swift 6. The helper detects that combination and uses the matching public interface inside the build directory. The SDK also needed the explicit SwiftUI state wrapper alias. No toolchain files changed. The linker warned about missing optional CommandLineTools search directories for usr/lib and Library/Frameworks. Linking succeeded.

## Remaining live checks

No real Claude request, plan sign-in check, paid usage, real screenshot, target window enumeration, physical mouse click, global keyboard or pointer event, microphone input, speech recognition or privacy grant was exercised. Live CLI output and plan eligibility, API access, event delivery, permission persistence, Retina scaling and other macOS versions remain unverified.

For a separately authorized evaluation, use an isolated Mac account and a blank TextEdit window. Inspect permissions individually, check the selected account and its spending controls, review the first capture before sharing and try a harmless one-line insertion. Move or cover the target before approving a pointer action to confirm refusal. Test dictation separately. Revoke unneeded access afterward.
