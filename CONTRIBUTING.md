# Contributing

Build on macOS 14 or newer with Swift 6 and the macOS SDK. Fork the repository and work on a short-lived branch. Run `scripts/claude-computer-use test` before sending a pull request. For UI or session changes, also run the optional window checks in [VERIFICATION.md](VERIFICATION.md).

Use a simulated driver, temporary CLI fixture or generated window content for examples and tests. Include the observed behavior, the expected behavior and the commands you ran. Keep tests independent of network access, sign-ins and macOS privacy grants.

- Put tool schema validation in `Action.swift` and `Messages.swift`.
- Keep approval, cancellation and idle behavior in `Session.swift`. Preserve one approval per operation.
- Keep the API and subscription paths separate. A provider failure must end the run.
- Keep the simulator independent of live capture and input.

Review your diff for private information. Never attach user window captures, keys, account data, local environment files or raw Claude transcripts. See [SECURITY.md](SECURITY.md) for sensitive reports. Contributions are distributed under the [MIT license](LICENSE).
