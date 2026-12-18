# LiveStrip

What the agent is doing now: one bordered line above the composer with a running mark and the current step, the elapsed time, output tokens and plan step in muted ink, and the Stop button at the right. `AgentChatPane` shows it while a turn runs.

```dart
import 'package:agent_kit/agent_kit.dart';
```

## Parameters

| Parameter | Type | Notes |
|---|---|---|
| `status` | `LiveStatus` | Required. `LiveStatus.of(snapshot)` reads the step, start time, output tokens and plan count from a `ChatSnapshot`. |
| `onStop` | `VoidCallback?` | Stop. The button is drawn disabled when null. |
| `now` | `DateTime?` | Replaces the wall clock (tests, the gallery); the time then stands still. Without it the strip ticks every second. |

While the run waits (`RunInfo.waitingUntil`), the step reads "Waiting for quota  ·  resumes in 12s", or for `waitReason` `retry` "Attempt N  ·  retrying in 12s" (`RunInfo.waitAttempt`, from `RunWaiting.attempt`; "Retrying in 12s" without it).

`LiveStatus.step` is "Waiting for approval" or "Waiting for your answer" while something waits, else the newest running tool ("Running npm test", "Reading a.ts", "Searching ...", "Editing ...", "Writing ...", "Fetching ..."), "Thinking…" while thinking streams, and "Working" otherwise. The time comes from `run.startedAt`, the tokens from `usage.outputTokens` and "Plan 3/4" from the snapshot's plan; each part is left out when the data is missing.

`LiveStrip.stopKey` is the key of the Stop button. The strip is 44 dp tall at least and the button is 44 dp square.

`AgentComposer(showStop: false)` leaves Stop out of the composer; the pane passes it so Stop lives in the strip only. With it off, a running composer keeps to one row (model pick, Steer/Queue, Send) and leaves out the workspace pick.
