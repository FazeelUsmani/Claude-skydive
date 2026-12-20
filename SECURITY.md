# Security

This is an experimental, supervised desktop assistant. Use Sandbox for evaluation. Live mode requires powerful system access. Limit it to a disposable Mac account or VM without sensitive information.

## Reporting a concern

Use GitHub’s **Report a vulnerability** button in this repository’s Security tab if available. If private reporting is unavailable, open an issue asking the maintainer for a private channel. Keep exploitation details and personal data out of the public issue. Include only a sanitized description, affected version and an offline reproduction in the private report.

## If a session behaves unexpectedly

Press **Stop**, disconnect the test environment if necessary and check the target application. Stop cannot reverse completed input or recall transmitted data. Quit the app and revoke unneeded access in System Settings. If a secret may have been shared, revoke or rotate it at its provider.

## Trust boundaries

Claude's output and window contents may be misleading. Mechanical checks cannot infer the consequences of a click. Inspect the exact window, text and destination yourself. The CLI integration trusts the installed Claude Code executable, its account, administrator policies and managed extensions. Use only a trusted installation and verify your plan and usage settings before approving anything. Never give Claude Code additional macOS privileges on behalf of this app.

The project distributes source. Local builds are ad-hoc signed. Review changes to the build scripts, executable locations and data flow before running a modified copy.
