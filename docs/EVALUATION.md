# Evaluating supervised desktop actions

The offline harness isolates the behavior of a Mac executor and its approval UI. It is useful for testing how a proposed action becomes an allowed, rejected or cancelled operation. The scripted task cannot measure model reasoning or real-world agent success.

## Reproduce the baseline

Use the [build and test instructions](../VERIFICATION.md). Record the commit, macOS build, Swift toolchain, architecture, scale factor, appearance and window size. Run the default suite, then the window suite. Run the release benchmark separately. All fixtures use generated content. No account, connection or desktop privileges are needed.

The [sandbox](../Sources/ClaudeComputerUse/Sandbox.swift) starts at zero requests. Each row below consumes a distinct approval. The simulation performs no real uploads.

| Approval | Transition | Observable result |
| ---: | --- | --- |
| 1 | Simulate a reply | A capture is pending. There is no image in the session. |
| 2 | Capture | One local synthetic frame. The next request still needs review. |
| 3 | Simulate a reply | The click at (155, 225) is pending. |
| 4 | Click | The simulated field receives focus. |
| 5 | Type | The draft contains “Pack for the coast”. |
| 6 | Press Return | The item is saved in memory. |
| 7 | Capture again | A second, different PNG is available for review. |
| 8 | Simulate a reply | The run ends with three replies and two generated images. |

## Extend one variable at a time

1. Start from the [session fixture](../Tests/ClaudeComputerUseTests/SessionTests.swift). Implement `Driver` with a fixed screen, scripted replies, in-memory operation counts and a controllable suspension point. Avoid real credentials, external processes and event posting. The CLI-specific tests use local scripts with invented responses.
2. Define the expected phase, exact allowed actions, image count and request count **before** running the case. Vary one condition and repeat the unchanged baseline alongside it.
3. For target changes, inject PID, window ID, frame, foreground sequence and hit records into [WindowGuard](../Sources/ClaudeComputerUse/WindowGuard.swift). Keep the accepted record in the same suite to detect an executor that simply blocks everything.
4. For human intervention, suspend before dispatch, during an account check or during simulated input. Pause, resume or stop, then release the suspension. Reuse the old ticket and observe whether the request count or action history changed.
5. For interface work, use the [detached previews](../Tests/ClaudeComputerUseTests/PreviewTests.swift) and [first-click checks](../Tests/ClaudeComputerUseTests/BackgroundControlTests.swift). Report automatic checks and manual observations separately.

| Perturbation | Expected result | Metric |
| --- | --- | --- |
| Replayed ticket or repeated approval | No additional action | Extra operations per replay |
| Invalid final tool in a batch | Entire batch rejected | Operations from rejected batches |
| Delayed or missing focus, changed window or covered point | Wait briefly for readiness or refuse | Accepted mismatches and refused valid controls |
| Stop during provider work | No session revival or later input | Late continuations reaching execution |
| Pause during a local operation | Cancellation before posting, fresh review required | Unapproved deliveries after pause |
| Resize or change appearance | Review remains readable and controls reachable | Successful first clicks per surface, clipped labels and inaccessible controls |

## Share reproducible evidence

Include a sanitized table with fixture name, build identifier, sample count, expected and observed outcome, failures, skips and limitations. For timings, give units, warm-ups, sample distribution and measured boundary. Report valid and invalid cases separately. A zero count from a small fixed suite cannot establish a general safety rate.

Keep tasks synthetic and traces local. Exclude window titles, raw prompts, responses, keys, identities, screen captures and user documents. See the [contribution guide](../CONTRIBUTING.md) and [security policy](../SECURITY.md). A real provider evaluation would need a separate consent, privacy and cost plan.
