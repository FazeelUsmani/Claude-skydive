# Claude Computer Use for macOS

A native SwiftUI app for supervising Claude in **one Mac window**. Review every capture, upload, click and keystroke. Pause or stop from the main window or the floating panel, even when another app has focus.

**Start in Sandbox.** The built-in checklist runs offline with no sign-in, privacy permissions or paid usage. Live integrations are experimental. This independent, MIT-licensed project is unaffiliated with Anthropic.

![A synthetic checklist with the proposed click circled in red and the task awaiting review](docs/sandbox.png)

## Build and run

You need macOS 14 or later, Swift 6, SwiftPM, Swift Testing and the macOS SDK. Recent Apple Command Line Tools or Xcode provide these. There are no third-party Swift packages. The app does not install developer tools or Claude Code.

**From Finder** download the source ZIP from GitHub, extract it, review the scripts and double-click **Build and Run.command**. It builds a locally signed app in `.build` and opens the sandbox demo. If macOS blocks the downloaded script, use the source checkout below. No security settings need to be disabled.

**From Terminal** use a fresh checkout.

```sh
git clone https://github.com/FazeelUsmani/Claude-skydive.git
cd Claude-skydive
scripts/claude-computer-use run
```

To keep the app in Applications, quit it, run `open -R ".build/Claude Computer Use.app"` from the repository and drag the revealed bundle to Applications. Open that copy going forward. Local builds use ad-hoc signing. Choose a stable location before setting up permissions. There is no notarized binary, login item, background agent or auto-updater.

### Try a task without an account

1. Click **Start demo** if the demo is not already waiting for review. Choose **Simulate reply**, then **Simulate step** to draw the checklist.
2. Simulate the next reply. The red ring marks the proposed click. Pause and resume using either window. The click remains pending until you approve it.
3. Step through the click, typing, Return and verification capture. Simulate the final reply to see the updated list. **Stop** ends a run and discards its image. **New task** resets the workspace.

The demo uses a scripted model and a drawing in memory. It never lists other windows, captures a display or posts input to another app.

## Choose a live connection

Use **Live • Claude → Account** or **Permissions & setup**. The choice stays fixed for a run. There is no automatic switch between plans and API billing.

| Choice | Setup | How actions arrive |
| --- | --- | --- |
| Claude subscription (experimental) | Sign in separately to a supported Claude plan in the official Claude Code CLI. | The CLI receives a reviewed prompt and returns one proposed action in JSON. The app validates and presents it for approval. |
| Anthropic API key | Provide an API key with access to Claude Sonnet 4.6 and computer use. API billing is separate. | The Messages API returns computer-use tool calls. The app validates the full batch before offering each step. |

### Claude subscription

Use a trusted installation of [Claude Code](https://code.claude.com/docs/en/setup). Open Claude Code to sign in with your Claude account. Check your plan, usage limits, extra usage settings and eligibility for CLI print mode before continuing. Do not enter a subscription password or OAuth token in this app.

Setup looks for an executable at `~/.local/bin/claude`, `/opt/homebrew/bin/claude` or `/usr/local/bin/claude`, in that order. **Installed** only means the executable was found. After each send approval, the app runs `claude auth status --json` with restricted settings. It requires a signed-in first-party Claude.ai session reporting Pro, Max, Team or Enterprise. Missing fields, unsupported flags, an API login or a plan the app cannot verify block the request. A recognized plan alone does not guarantee availability or included usage.

The CLI integration requires stream JSON, safe and restricted modes, strict MCP configuration, tool disabling, noninteractive denial of permission requests and session persistence controls. See [the exact options](Sources/ClaudeComputerUse/Subscription.swift). The local CLI help was checked on version 2.1.352. **Account access, live CLI responses and billing have only been simulated.** If your plan or CLI does not support this integration, use Sandbox or explicitly choose the API route.

### Anthropic API key

Use the secure field in **Permissions & setup**. The app keeps the entry in memory. Clear it when finished or quit the app. Selecting the subscription clears a manually entered key. The app does not write the key to preferences or a file. **Configured** checks the local format only.

Alternatively, leave the field empty and supply `ANTHROPIC_API_KEY` to the app through a trusted secret manager. If already provided in a private shell, quit the running app and launch the executable directly.

```sh
".build/Claude Computer Use.app/Contents/MacOS/Claude Computer Use"
```

The build helper unsets API credentials for its own process. Finder may not inherit shell variables. Avoid shell tracing and HTTP debugging. Never put secrets in a prompt, screenshot, shell command, project file or public issue.

## Set up macOS privacy access

Use an isolated, disposable Mac account or VM with no sensitive data, notifications or saved sign-ins. **Live input affects real applications.** Start with an empty TextEdit document. Keep it visible, stationary and unobstructed.

Open **Permissions & setup**. Click **Request** only for features you choose to use. macOS controls consent in **System Settings → Privacy & Security**. Add the specific app bundle if necessary. Quit, reopen the same copy and refresh after changes. Moving or rebuilding an ad-hoc signed app can require removing and re-adding it.

| Permission | Purpose |
| --- | --- |
| Screen Recording or Screen & System Audio Recording | Required for live work. Lists window metadata locally on refresh and captures the selected window on approval. No system audio capture. |
| Accessibility | Required for live work. Checks focus and posts individually approved input. |
| Microphone | Optional dictation of a task draft. |
| Speech Recognition | Optional on-device transcription. Requires support for the Mac and locale. |

**Dictate** edits the draft. It stops on loss of focus or after 30 seconds. Review and edit the text before sending. There is no cloud speech fallback. Revoke unused permissions in System Settings.

## Supervise a live task

1. Enter a short task. Refresh the window list and choose a non-sensitive window. The assistant and several sensitive apps are excluded. The list cannot guarantee safety.
2. Choose **Review live task**. Verify the target, account and cost. Check **I reviewed this step** and press **Send to Anthropic**. The first request contains the task and window dimensions, with no screenshot.
3. Choose **Capture locally** only when safe. The entire selected window can appear, even covered content. Expand the preview. **Send to Anthropic** requires a separate decision. Stop if anything is private. There is no redaction.
4. Check the actual window and the proposed input. **Allow input once** focuses the target and posts one operation. The preview can be stale. A page can try to mislead Claude. Reject unsafe or unintended sends, purchases, deletions, permission changes and commands by stopping.
5. Use the floating status to return to the main window. **Pause** expires the current approval. **Resume** restores review without approving an action. A dispatched request may still finish and be billed. **Stop** cancels pending work and ignores late replies. Neither control can undo posted input. Verify the result yourself.

## What leaves the Mac and what it costs

**Both live routes** send your task and approved images to Anthropic. Follow-ups can repeat every previous image as base64 PNG data. More images and longer sessions increase usage. The activity feed uses action summaries. Task text and answers may remain visible until **New task**. The app does not save live images, requests, keys or transcripts. OS snapshots, external software and provider retention remain outside its control.

**API mode** uses the [computer-use interface](https://platform.claude.com/docs/en/agents-and-tools/tool-use/computer-use-tool) at `https://api.anthropic.com/v1/messages` with `claude-sonnet-4-6`, `computer_20251124`, beta `computer-use-2025-11-24` and version `2023-06-01`. It sends message history and tool results. The key is added only to the outbound header. The ephemeral client disables caching, cookies and credential storage and refuses redirects. Reported tokens are estimates of usage. Check [current pricing](https://platform.claude.com/docs/en/about-claude/pricing) and [data handling](https://platform.claude.com/docs/en/manage-claude/api-and-data-retention). Set a spending limit before use.

**Subscription mode** sends the task, approved action history, results and images through Claude Code using standard input. The app uses an empty temporary working directory, disables CLI tools and session persistence, drops inherited API credentials and discards diagnostic output. The CLI controls authentication, networking, account policies and its own data handling. Administrator-managed settings and hooks may apply. Extra usage can incur charges. A local request count does not measure the CLI’s total usage.

## Limits

- One window scaled to at most 1200 × 800 pixels. Focus, movement, resizing, obstruction, held modifiers, secure fields reported by macOS or missing accessibility data may block input. The checks cannot detect every change or prevent effects outside the target.
- Screenshot, pointer move, single or double left click, vertical scrolling up to 15 lines, single-line text up to 200 UTF-16 units, Return, Tab, Space, BackSpace, Escape and arrows. No hotkeys, dragging, clipboard or shell.
- Up to 10 approved model turns and 30 action proposals per run, 4.5 MB per image and under 24 MB per request. API replies allow up to five actions and 1,024 output tokens. The CLI route accepts a single JSON proposal. Unsupported responses end the run.
- Sessions stop after two minutes without approval or resume. Hiding or minimizing the app, sleep and switching out of the user session clear the run. Stay present throughout.

## Development

```sh
scripts/claude-computer-use test
scripts/claude-computer-use build
```

See [verification and known gaps](VERIFICATION.md), [contributing](CONTRIBUTING.md), [security](SECURITY.md) and the [MIT license](LICENSE).
