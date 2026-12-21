# Claude Skydive — supervised computer use for macOS

**Claude Computer Use** is a native SwiftUI app for supervising Claude in one Mac window. See the proposed click or text before you approve it. Pause or stop from the main window or floating panel.

[Build and run](#build-and-run) · [Offline demo](#try-a-task-without-an-account) · [Live setup](#choose-a-live-connection) · [Mac permissions](#set-up-macos-privacy-access) · [Test results](VERIFICATION.md) · [Contribute](CONTRIBUTING.md)

![Claude Computer Use in dark mode. A red ring marks a proposed click on Add a reminder. Pause, Stop and Continue reviewing remain visible.](docs/sandbox.png)

*The offline sandbox waits for your approval. All screenshots in this guide show the app’s SwiftUI views with generated data. Select an image to enlarge it or [browse the screenshots](docs).*

## Build and run

**Start offline.** The checklist demo needs no account, API key, privacy permissions or paid usage. It draws the checklist in memory and never controls other apps.

Use **macOS 14 or later** with Apple Command Line Tools or Xcode providing Swift 6, SwiftPM, Swift Testing and the macOS SDK. This is a source build with no third-party Swift packages. The helper installs nothing. If you’re unsure about your tools, check `swift --version` and `xcrun --show-sdk-path` in Terminal.

### Option A · Terminal

Open Terminal in a directory where you want to keep the project. Use a fresh checkout to avoid replacing an existing locally signed copy.

```sh
git clone https://github.com/FazeelUsmani/Claude-skydive.git
cd Claude-skydive
scripts/claude-computer-use run
```

### Option B · Finder

1. On GitHub, choose **Code → Download ZIP** and extract the archive.
2. Open the extracted folder, review the scripts and double-click **Build and Run.command**.
3. If macOS blocks the downloaded script, leave security settings enabled and use the Terminal checkout above.

Both launchers build `.build/Claude Computer Use.app`. Wait for **Build complete!** and the demo window. The launcher opens the first review immediately. Opening the app directly later shows the sandbox home screen.

### Try a task without an account

| Opening the app directly | Starting with the launcher |
| --- | --- |
| ![Sandbox home with Start demo, the Sandbox and Live selector and Permissions and setup](docs/welcome.png) | ![Ready to send with zero simulated requests, a two-minute timer and Simulate reply](docs/start.png) |
| Select **Sandbox → Start demo**. | Check for **Simulation • Nothing leaves this Mac** and **0 simulated requests**. |

If the timer has already expired, choose **New task → Start demo**.

1. Choose **Simulate reply**. The next step is **Capture window** and the sidebar shows **1 simulated request**.
2. Choose **Simulate step** to generate the first checklist image, then **Simulate reply**. Look for the red ring on **Add a reminder** in the screenshot at the top of this page.
3. Try **Pause** and **Resume**. The proposed click should still be waiting for your review.
4. Choose **Simulate step** four times. Review the click, the text “Pack for the coast”, Return and the final capture in turn.
5. Choose **Simulate reply** to finish. Verify the new item at the top of the list and **3 simulated requests**.

| First simulated reply | Finished checklist |
| --- | --- |
| ![Capture window awaiting review after one simulated request](docs/capture.png) | ![Pack for the coast appears above Check train times and Book a room after three simulated requests](docs/finished.png) |

The [offline evaluation guide](docs/EVALUATION.md) lists the expected result of each of the eight approvals.

### Take more time to review

The timer shows the time left in the main window, expanded preview and floating panel. It starts at two minutes and restarts on each approval or **Resume**. It keeps counting while paused and during requests.

![Compact layout with a Stopping soon warning, 30 seconds left and Continue reviewing](docs/warning.png)

**Continue reviewing** gives you another two minutes while a decision is pending. It keeps the preview, clears any checkmark and invalidates the previous approval. It sends nothing and performs no action. For a live upload, check **I reviewed this step** again and choose **Send to Anthropic** separately.

**Stop** ends the task immediately and shows **Stopped**. If the timer expires, the status and activity history show **Stopped — review timed out**. Both discard pending steps, approvals and the session preview. Choose **New task** to start over. A live request already sent may still be billed.

### Keep the app in Applications

This step is optional. Quit the app, run `open -R ".build/Claude Computer Use.app"` from the repository and drag the revealed bundle to Applications. Open that copy going forward. Local builds use ad-hoc signing. Choose a stable location before setting up permissions. There is no notarized binary, login item, background agent or auto-updater.

## Choose a live connection

**Live mode is optional and experimental.** Both connections can send data to Anthropic and incur costs. Read [what leaves the Mac](#what-leaves-the-mac-and-what-it-costs) before connecting.

End any demo and choose **New task**. Select **Live • Claude** in the sidebar, then open **Permissions & setup** at the bottom left. Pick one connection. The choice stays fixed for the run. There is no automatic switch between subscription and API billing.

| Claude subscription | Anthropic API key |
| --- | --- |
| ![Subscription tab with Claude Code installed and screen access still required](docs/subscription.png) | ![API tab with an empty secure field and Screen Recording required](docs/api.png) |
| Sign in separately to a supported plan in Claude Code. The CLI returns one proposal at a time. | Use a key with access to Claude Sonnet 4.6 and computer use. API billing is separate. The app validates the complete batch of proposed actions. |

### Claude subscription

Use a trusted installation of [Claude Code](https://code.claude.com/docs/en/setup). Open Claude Code to sign in with your own Claude account. Check [plan access](https://support.claude.com/en/articles/11145838-use-claude-code-with-your-pro-max-or-ultra-plan), [usage credits](https://support.claude.com/en/articles/12429409-manage-usage-credits-for-paid-claude-plans) and [Claude Code terms](https://code.claude.com/docs/en/legal-and-compliance) before using CLI print mode. Do not enter a subscription password or OAuth token in this app. The app does not convert a subscription into API access.

Setup looks for an executable at `~/.local/bin/claude`, `/opt/homebrew/bin/claude` or `/usr/local/bin/claude`, in that order. **Installed** only means the executable was found. After each send approval, the app runs `claude auth status --json` with restricted settings. It requires a signed-in first-party Claude.ai session reporting Pro, Max, Team or Enterprise. Missing fields, unsupported flags, an API login or a plan the app cannot verify block the request. A recognized plan alone does not guarantee availability or included usage.

The CLI integration requires stream JSON, safe and restricted modes, strict MCP configuration, tool disabling, noninteractive denial of permission requests and session persistence controls. See [the exact options](Sources/ClaudeComputerUse/Subscription.swift). A live text-only Max request was verified with Claude Code 2.1.352. Other plans and billing remain unverified. If your plan or CLI does not support this integration, use Sandbox or explicitly choose the API route.

### Anthropic API key

Use the secure field in **Permissions & setup**. The app keeps the entry in memory. Clear it when finished or quit the app. Selecting the subscription clears a manually entered key. The app does not write the key to preferences or a file. **Configured** checks the local format only.

Alternatively, leave the field empty and supply `ANTHROPIC_API_KEY` to the app through a trusted secret manager. If already provided in a private shell, quit the running app and launch the executable directly.

```sh
".build/Claude Computer Use.app/Contents/MacOS/Claude Computer Use"
```

The build helper unsets API credentials for its own process. Finder may not inherit shell variables. Avoid shell tracing and HTTP debugging. Never put secrets in a prompt, screenshot, shell command, project file or public issue.

## Set up macOS privacy access

Use an isolated Mac account or VM without sensitive documents, notifications or saved sign-ins. **Live input affects real apps.** The following examples use simulated permission states and a fictional **Sample Editor**. The walkthrough stops at the first review without sending a request.

### Identify the right copy and enable screen access

1. In **Permissions & setup**, scroll to **Show this app in Finder**. Check the exact path of **Claude Computer Use**. The separate **Claude** app and old build copies have different identities.
2. If you choose to use Live, select **Request** beside **Screen Recording**. In **System Settings → Privacy & Security → Screen & System Audio Recording** (called **Screen Recording** on some versions), verify the exact app. Access allows window listing and reviewed captures. This app does not record system audio.
3. Close the setup sheet with **Done**. If macOS requires a restart of the app, quit and reopen that same copy, then choose **Refresh** in setup. Confirm **Screen Recording** shows **Allowed**. If it still says **Required**, verify the path again. Moving or rebuilding an ad-hoc signed app can invalidate access.

![Scrolled setup sheet showing Show this app in Finder, the two optional voice permissions, Privacy and Security, Refresh and Done](docs/voice.png)

**Voice is optional.** Leave **Microphone** and **Speech Recognition** off for a typed task. For dictation, request both in the sheet and choose **Dictate** in the task sidebar. On-device recognition requires a supported Mac and locale. Dictation stops on loss of focus or after 30 seconds. Review the draft before sending. There is no cloud speech fallback.

### Select a target window

Close setup. Open an empty TextEdit document and keep it stationary, visible and unobstructed. In **Live**, use the circular arrow beside **Choose window** to refresh the list. Select the blank document. Verify its title, app and bundle identifier. For TextEdit, expect `com.apple.TextEdit`.

![Sample Editor selected under Target window with the app name, bundle ID, Request access and Check focus controls visible](docs/target.png)

### Ask First for one app

**Accessibility** appears as **System & App Protection Override** on the tested macOS 27.3 system. The general status alone cannot establish access to the selected app. The app checks keyboard focus and input separately.

1. If access already exists, choose **Check focus**. Otherwise, choose **Request access** for the displayed app only. Check the macOS prompt and keep the scope at **Ask First** for that app. Decline unexpected scope. Access can cover other documents in the same app. The executor remains bound to the selected window.
2. The app waits up to 60 seconds. **Check decision** ends the wait and checks once. A negative result can mean pending, dismissed or denied. **Cancel wait** ends local monitoring. Dismiss any remaining system dialog separately.
3. After **Access detected**, choose **Check focus** yourself. This may activate the target. Return to the assistant and look for **Window and focus verified. No input sent.** No Claude account, task, image or request is needed for this check.

| Waiting for a decision | Access detected |
| --- | --- |
| ![Awaiting permission for Sample Editor with Cancel wait and Check decision](docs/awaiting.png) | ![Access detected and Check focus available before any task can start](docs/access.png) |

![Verified local focus in the sample editor. The task is ready to review, with no input sent.](docs/focus.png)

Changing targets, refreshing the window list, losing access or invalidating the window requires fresh verification. A successful focus check cannot approve a capture, upload or input.

**Compatibility.** Per-app requests require macOS 27.3 or later and a build with the target-specific Accessibility symbols (tested with Swift 6.4.4 and the macOS 27.3 SDK). On older macOS versions the app can check pre-existing Accessibility trust but cannot request scoped consent. On macOS 27.3+, a build compiled without the target check blocks live use. No version falls back to requesting all-app access. The successful TextEdit case establishes access during one run. How long a temporary grant lasts and when macOS prompts again remain unverified. Use Sandbox if scoped consent is unavailable.

## Supervise a live task

1. Enter a short, non-sensitive task for the verified target. For a blank test document, try `Type “Hello from Claude Skydive.” in this blank document.` The assistant and several sensitive apps are excluded from the list. You are responsible for verifying the selected window.
2. Choose **Review live task**. Confirm the target, task, connection and cost. At this point you can **Stop** without sending anything.

![The first live review for a fictional blank editor shows No window captured, zero requests, an unchecked confirmation and a disabled Send to Anthropic button](docs/send.png)

3. To proceed, check **I reviewed this step** and choose **Send to Anthropic**. The first request contains the task and window dimensions with no screenshot.
4. Choose **Capture locally** only when safe. The entire selected window can appear, even covered content. Expand the preview. **Send to Anthropic** requires a separate decision. Stop if anything is private. There is no redaction. Later sends can include earlier approved images again.
5. Check the actual window and the proposed input. **Allow input once** attempts one operation after fresh checks. Confirm the intended field has the caret. A focused field can change within the same window and the preview can be stale. A page can try to mislead Claude. Stop on unexpected sends, purchases, deletions, permission changes or commands.
6. Use the floating status to return to the main window. **Pause** expires the current approval. **Resume** restores review without approving an action. **Stop** cancels pending work and ignores late replies. Neither control can undo posted input. Verify the result yourself.

> **One supervised TextEdit run passed.** On macOS 27.3, the operator used TextEdit-only **Ask First** access, verified focus, reviewed a click and approved typing `Hello from Claude Skydive.` The operator saw the exact text in both the live document and the local preview. Earlier attempts were blocked. See [the run, earlier failures and open questions](VERIFICATION.md).

That live run took six app requests. The operator reviewed three distinct TextEdit captures containing only test content and sent them to Anthropic. Later requests can resend earlier images. A separate macOS direct screen and audio access prompt disappeared during interaction. The choice was not observed, so the run cannot establish which setting was necessary.

### If the app blocks input

Check the failure message before trying again. For missing control access, verify the exact target in Privacy & Security. For a window mismatch, bring that window forward, dismiss sheets, place the caret manually, keep the window stationary and refresh the target list. Release modifier keys and mouse buttons. Try **Check focus** before starting a new task. Stop if the identity remains uncertain. A successful check does not authorize later input.

For a specific proposed click, select the same stationary target in a new setup, complete **Check focus**, then expand **Check pointer location**. Enter the original X and Y in image pixels from the top left, within the displayed ranges. **Check point** activates the window and asks macOS which window would receive the click. Return to the assistant to read the result. It takes no image, sends no request and creates no input events. The result applies only at that moment. A mouse-ignoring overlay can still hide content visually. Inspect the target yourself before approving any input.

## What leaves the Mac and what it costs

**Both live routes** send your task and approved images to Anthropic. Follow-ups can repeat every previous image as base64 PNG data. More images and longer sessions increase usage. The activity feed uses action summaries. Task text and answers may remain visible until **New task**. The app does not save live images, requests, keys or transcripts. OS snapshots, external software and provider retention remain outside its control.

**API mode** uses the [computer-use interface](https://platform.claude.com/docs/en/agents-and-tools/tool-use/computer-use-tool) at `https://api.anthropic.com/v1/messages` with `claude-sonnet-4-6`, `computer_20251124`, beta `computer-use-2025-11-24` and version `2023-06-01`. It sends message history and tool results. The key is added only to the outbound header. The ephemeral client disables caching, cookies and credential storage and refuses redirects. Reported tokens are estimates of usage. Check [current pricing](https://platform.claude.com/docs/en/about-claude/pricing) and [data handling](https://platform.claude.com/docs/en/manage-claude/api-and-data-retention). Set a spending limit before use.

**Subscription mode** sends the task, approved action history, results and images through Claude Code using standard input. The app uses an empty temporary working directory, disables CLI tools and session persistence, drops inherited API credentials and discards diagnostic output. The CLI controls authentication, networking, account policies and its own data handling. Administrator-managed settings and hooks may apply. Extra usage can incur charges. A local request count does not measure the CLI’s total usage.

## Limits

- One window scaled to at most 1200 × 800 pixels. Focus, movement, resizing, obstruction, held modifiers, secure fields reported by macOS or missing accessibility data may block input. The checks cannot detect every change or prevent effects outside the target.
- Screenshot, pointer move, single or double left click, vertical scrolling up to 15 lines, single-line text up to 200 UTF-16 units, Return, Tab, Space, BackSpace, Escape and arrows. No hotkeys, dragging, clipboard or shell.
- Up to 10 approved model turns and 30 action proposals per run, 4.5 MB per image and under 24 MB per request. API replies allow up to five actions and 1,024 output tokens. The CLI route accepts a single JSON proposal. Unsupported responses end the run.
- Stay present throughout the two-minute review window. Hiding or minimizing the app, sleep and switching out of the user session clear the run.

## Development

**Keep a separate development copy** with `scripts/claude-computer-use dev`. It builds and verifies `.build/Claude Computer Use Dev.app` without opening it or replacing the regular app. Its bundle ID is `local.claudecomputeruse.desktop.development`. Use Sandbox without granting access. Existing live permissions may not carry over to a different identity or a rebuilt ad-hoc binary.

**Testing Ask First alongside an authorized build?** Use only `scripts/claude-computer-use ask-first`. It creates `.build/Claude Computer Use Ask First.app` with the separate identifier `local.claudecomputeruse.desktop.askfirst`. It leaves the regular and Dev bundles in place and launches nothing. Repeating a build command replaces its own variant. Keep authorized bundles outside directories you might clean.

```sh
scripts/claude-computer-use test
scripts/claude-computer-use build
scripts/claude-computer-use benchmark
```

For research on human intervention, action validation and target changes, start with the [offline evaluation guide](docs/EVALUATION.md). It covers reproducible fixtures, metrics and the limits of a scripted model. See [verification and known gaps](VERIFICATION.md), [contributing](CONTRIBUTING.md), [security](SECURITY.md) and the [MIT license](LICENSE).

Claude Skydive is an independent project with no affiliation with or endorsement by Anthropic or any AI lab.
