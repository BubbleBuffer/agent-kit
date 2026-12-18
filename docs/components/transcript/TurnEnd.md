# TurnEnd

The closing line of a finished turn: "Worked 31s · 1 file +4 −0" under a hairline, with "Review changes" at the right. `TranscriptList` draws it after the last item of each turn (a turn runs from a user message to the next one) that took time or changed files.

```dart
import 'package:agent_kit/agent_kit.dart';
```

## Parameters

| Parameter | Type | Notes |
|---|---|---|
| `summary` | `TurnSummary` | Required. `TurnSummary.of(items)`: the time of the turn's finished activity groups (`activityElapsedMs`), the edits that stand (undone ones left out), their distinct files and lines added and removed. |
| `onReview` | `ValueChanged<List<FileEdit>>?` | "Review changes"; gets the edits. Left out when null or when no file changed. |

## Behaviour

- `TranscriptList.running` (the pane passes it) holds back the line of the last turn while the agent runs. Without it, the last turn closes as soon as it has work.
- A turn with no activity time and no edit has no line. A turn before the first user message has none either.
- The button is `TranscriptActions.onReviewChanges`; the pane passes the host's through.
