# Claude Skydive — supervised computer use for macOS

**Claude Computer Use** is a native SwiftUI app that lets you review a Claude agent’s next action in one Mac window. Inspect the proposed click or text, approve each capture and upload separately, and pause or stop from the main window or floating panel.

**Start offline.** Add a reminder to a simulated trip checklist. No account, API key, privacy permissions or paid usage are needed. The demo draws its own window in memory and never controls other apps.

[Try the demo](#build-and-run) · [Live setup](#choose-a-live-connection) · [Privacy and costs](#what-leaves-the-mac-and-what-it-costs) · [Test results](VERIFICATION.md) · [Contribute](CONTRIBUTING.md)

## Build and run

You’ll need **macOS 14 or later** and Apple Command Line Tools or Xcode with Swift 6, SwiftPM, Swift Testing and the macOS SDK. This is a source build with no third-party Swift packages. The helper installs nothing.

**From Terminal**, run these commands in a directory where you want to keep the project.

```sh
git clone https://github.com/FazeelUsmani/Claude-skydive.git
cd Claude-skydive
scripts/claude-computer-use run
```

**From Finder**, choose **Code → Download ZIP** on GitHub, extract the ZIP, review the scripts and double-click **Build and Run.command** in the extracted folder. If macOS blocks the downloaded script, use the Terminal checkout above. Leave macOS security settings enabled.

Both paths build `.build/Claude Computer Use.app` and open the offline demo. Wait for **Build complete!** in Terminal. If the build fails, check `swift --version` and `xcrun --show-sdk-path` before troubleshooting the app.

### Try a task without an account

On the [first review screen](docs/start.png), look for **Ready to send**, **Simulation • Nothing leaves this Mac** and **0 simulated requests**. The launcher starts the two-minute review timer immediately. If you opened the app directly, choose **Sandbox → Start demo**. If it already timed out, choose **New task → Start demo**.

1. Choose **Simulate reply**, then **Simulate step** to generate the first checklist image.
2. Choose **Simulate reply** again. The red ring marks the proposed click. Try **Pause** and **Resume**. The click should still be waiting for your review.
3. Choose **Simulate step** four times, reviewing the click, the text “Pack for the coast”, Return and the final capture in turn.
4. Choose **Simulate reply** to finish. Look for **Finished**, **3 simulated requests** and the new item at the top of the [completed checklist](docs/finished.png).

![Dark sandbox showing a proposed click on Add a reminder, a two-minute countdown, Continue reviewing, Pause and Stop](docs/sandbox.png)

All four screenshots show the app’s SwiftUI workspace with generated data. The [offline evaluation guide](docs/EVALUATION.md) lists the expected result of each of the eight approvals.

### Take more time to review

The main window, expanded preview and floating panel show the time left before automatic stop. The two-minute timer starts with the task and restarts on each approval or **Resume**. It keeps counting while paused and while a request is in progress. A [warning appears at 30 seconds remaining](docs/warning.png).

While a decision is pending, choose **Continue reviewing** in the main window or expanded preview for a fresh two minutes. This keeps the same preview and proposed step, clears any checkmark and invalidates the old approval. It sends nothing and performs no action. For a live upload, check **I reviewed this step** again and choose **Send to Anthropic** separately.

**Stop** ends the task immediately and shows **Stopped**. If the timer expires, the status and activity history show **Stopped — review timed out**. Both paths discard pending steps, approvals and the session preview. Choose **New task** to try again. A live request already sent may still be billed.

### Keep the app in Applications

This step is optional. Quit the app, run `open -R ".build/Claude Computer Use.app"` from the repository and drag the revealed bundle to Applications. Open that copy going forward. Local builds use ad-hoc signing. Choose a stable location before setting up permissions. There is no notarized binary, login item, background agent or auto-updater.

## Choose a live connection

**Live mode is experimental.** It uses ScreenCaptureKit and macOS input services. Both connections can send data to Anthropic and incur costs. Read [what leaves the Mac](#what-leaves-the-mac-and-what-it-costs) before connecting.

> **One supervised TextEdit run passed.** On macOS 27.3, the operator used TextEdit-only **Ask First** access, verified focus, reviewed a click and approved typing `Hello from Claude Skydive.` The operator saw the exact text in both the live document and the local preview. Earlier attempts were blocked. See [the run, earlier failures and open questions](VERIFICATION.md).

That live run took six app requests. The operator reviewed three distinct TextEdit captures containing only test content and sent them to Anthropic. Later requests can resend earlier images. A separate macOS direct screen and audio access prompt disappeared during interaction. The choice was not observed, so the run cannot establish which setting was necessary.

End any demo and choose **New task**. Choose **Live • Claude** and select a connection in the sidebar or **Permissions & setup**. The choice stays fixed for a run. There is no automatic switch between plans and API billing.

| Choice | Setup | How actions arrive |
| --- | --- | --- |
| Claude subscription (experimental) | Sign in separately to a supported Claude plan in the official Claude Code CLI. | The CLI receives a reviewed prompt and returns one proposed action in JSON. The app validates and presents it for approval. |
| Anthropic API key | Provide an API key with access to Claude Sonnet 4.6 and computer use. API billing is separate. | The Messages API returns computer-use tool calls. The app validates the full batch before offering each step. |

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

Use an isolated, disposable Mac account or VM with no sensitive data, notifications or saved sign-ins. **Live input affects real applications.** Start with an empty TextEdit document. Keep it visible, stationary and unobstructed.

Open **Permissions & setup**. Click **Request** only for features you choose to use. macOS controls consent in **System Settings → Privacy & Security**. Use **Show this app in Finder** to locate the running copy. Close the setup sheet with **Done** before quitting. An open sheet can prevent Quit & Reopen from terminating the old process. Reopen that same copy and refresh after changes. Moving or rebuilding an ad-hoc signed app can require renewed consent.

| Permission | Purpose |
| --- | --- |
| Screen Recording or Screen & System Audio Recording | Required for live work. Lists window metadata locally on refresh and captures the selected window on approval. No system audio capture. |
| Accessibility (System & App Protection Override on macOS 27.3) | Required for live work. Checks focus and posts individually approved input. Limit control to the target app where supported. |
| Microphone | Optional dictation of a task draft. |
| Speech Recognition | Optional on-device transcription. Requires support for the Mac and locale. |

### Ask First for one app

1. With Screen Recording already available, close setup. In **Live**, refresh the list and select a safe window. Verify the app name, bundle identifier and window. For TextEdit the identifier is `com.apple.TextEdit`. No Claude account or task is needed for this check.
2. If the target already has access, choose **Check focus**. Otherwise, **Request access** asks macOS about the displayed app only. Permission applies to the application, potentially including other documents. The executor remains bound to the selected window. Check the system prompt and decline any unexpected scope. Stay with **Ask First**. There is no need to enable control of all applications.
3. **Awaiting permission** lasts at most 60 seconds of monotonic time. The app rechecks without prompting. **Check decision** ends the wait immediately. A negative result can mean a pending, dismissed or denied prompt. **Cancel wait** stops local monitoring. Dismiss any remaining system dialog separately. Neither a late response nor a successful grant starts a task.
4. After consent, choose **Check focus** yourself. This can activate the target. Verify the result before proceeding. Changing the selection, refreshing the list, losing access or invalidating the window requires fresh verification. A successful check cannot approve a capture, upload or input.

**Compatibility.** Per-app requests require macOS 27.3 or later and a build with the target-specific Accessibility symbols (tested with Swift 6.4.4 and the macOS 27.3 SDK). On older macOS versions the app can check pre-existing Accessibility trust but cannot request scoped consent. On macOS 27.3+, a build compiled without the target check blocks live use. No version falls back to requesting all-app access. The successful TextEdit case establishes access during one run. How long a temporary grant lasts and when macOS prompts again remain unverified. Use Sandbox if scoped consent is unavailable.

**Dictate** edits the draft. It stops on loss of focus or after 30 seconds. Review and edit the text before sending. There is no cloud speech fallback. Revoke unused permissions in System Settings.

## Supervise a live task

1. Enter a short task. Refresh the window list and choose a non-sensitive window. The assistant and several sensitive apps are excluded. The list cannot guarantee safety. Select **Check focus** to activate the target and check its identity and keyboard focus locally. This step takes no image, sends no request and posts no input. It does change the active application. Return to the assistant to read the result.
2. Choose **Review live task**. Verify the target, account and cost. Check **I reviewed this step** and press **Send to Anthropic**. The first request contains the task and window dimensions, with no screenshot.
3. Choose **Capture locally** only when safe. The entire selected window can appear, even covered content. Expand the preview. **Send to Anthropic** requires a separate decision. Stop if anything is private. There is no redaction.
4. Check the actual window and the proposed input. **Allow input once** attempts one operation after fresh checks. Confirm the intended field has the caret. A focused field can change within the same window and the preview can be stale. A page can try to mislead Claude. Stop on unexpected sends, purchases, deletions, permission changes or commands.
5. Use the floating status to return to the main window. **Pause** expires the current approval. **Resume** restores review without approving an action. A dispatched request may still finish and be billed. **Stop** cancels pending work and ignores late replies. Neither control can undo posted input. Verify the result yourself.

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
