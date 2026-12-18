// The closing line of a turn (`.turnend` in the mockup): "Worked 31s · 1 file
// +4 −0" with "Review changes" at the right, under a hairline. It shows after
// the last item of a finished turn that did work or changed files.

import 'package:agent_kit_core/agent_kit_core.dart'
    show ActivityGroup, FileEdit, TranscriptItem, UserMessage;
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import '../shared/run_intent.dart';
import '../theme/theme.dart';
import 'activity_group.dart';
import 'transcript_support.dart';

/// What a finished turn did: the time its activity groups took and the files
/// its edits changed (undone edits left out).
@immutable
class TurnSummary {
  /// Creates a summary.
  const TurnSummary({
    this.workedMs = 0,
    this.edits = const [],
    this.added = 0,
    this.removed = 0,
  });

  /// Reads the summary of one turn's [items].
  factory TurnSummary.of(List<TranscriptItem> items) {
    var ms = 0;
    final edits = <FileEdit>[];
    var added = 0, removed = 0;
    for (final item in items) {
      if (item is ActivityGroup && !item.isRunning) {
        ms += activityElapsedMs(item) ?? 0;
      } else if (item is FileEdit && !item.undone) {
        edits.add(item);
        added += item.diff.added;
        removed += item.diff.removed;
      }
    }
    return TurnSummary(
      workedMs: ms,
      edits: edits,
      added: added,
      removed: removed,
    );
  }

  /// Milliseconds the turn's activity took.
  final int workedMs;

  /// The edits that stand.
  final List<FileEdit> edits;

  /// Lines added and removed by [edits].
  final int added, removed;

  /// Distinct files [edits] touch.
  int get files => {for (final e in edits) e.diff.path}.length;

  /// Whether there is anything to say.
  bool get isEmpty => workedMs <= 0 && files == 0;
}

/// The line itself.
class TurnEnd extends StatelessWidget {
  /// Creates the line.
  const TurnEnd(this.summary, {super.key, this.onReview});

  /// What the turn did.
  final TurnSummary summary;

  /// "Review changes"; left out when null or when no file changed.
  final ValueChanged<List<FileEdit>>? onReview;

  @override
  Widget build(BuildContext context) {
    final t = context.bb;
    final base = ts(t.typeScale.uiSmall, t.muted, weight: Weight.regular);
    final strong = ts(t.typeScale.uiSmall, t.muted, weight: Weight.strong);
    final files = summary.files;
    final review = onReview;
    final parts = <InlineSpan>[
      if (summary.workedMs > 0)
        TextSpan(text: 'Worked ${formatDuration(summary.workedMs)}'),
      if (summary.workedMs > 0 && files > 0) const TextSpan(text: '  ·  '),
      if (files > 0) ...[
        TextSpan(text: '$files ${files == 1 ? 'file' : 'files'} '),
        TextSpan(
          text: '+${summary.added}',
          style: strong.copyWith(color: t.constructiveInk),
        ),
        const TextSpan(text: ' '),
        TextSpan(
          text: '−${summary.removed}',
          style: strong.copyWith(color: t.dangerInk),
        ),
      ],
    ];
    return Semantics(
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: t.colors.borderSubtle)),
        ),
        child: Padding(
          padding: const EdgeInsets.only(top: Space.xs),
          child: Row(
            children: [
              Expanded(
                child: Text.rich(TextSpan(children: parts), style: base),
              ),
              if (review != null && files > 0)
                RunActions(
                  tall: true,
                  child: TextBtn(
                    'Review changes',
                    color: t.ink,
                    size: ControlSize.xs,
                    intent: RunIntent(() => review(summary.edits)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Splits [items] into turns, each running from a user message to the item
/// before the next one, as lists of item indexes.
List<List<int>> turnsOf(List<TranscriptItem> items) {
  final turns = <List<int>>[];
  for (var i = 0; i < items.length; i++) {
    if (turns.isEmpty || items[i] is UserMessage) turns.add([]);
    turns.last.add(i);
  }
  return turns;
}
