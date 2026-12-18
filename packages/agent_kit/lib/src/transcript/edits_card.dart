// Consecutive file edits as one card (OpenCode's merged edits): a bordered box
// with one file row per edit, split by hairlines. The newest row's diff starts
// open when [openLast] is set. A lone edit stays a [FileEditRow].

import 'package:agent_kit_core/agent_kit_core.dart' show FileEdit;
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'file_edit_row.dart';
import 'transcript_item.dart';

class EditsCard extends StatelessWidget {
  const EditsCard(
    this.edits, {
    super.key,
    this.actions = const TranscriptActions(),
    this.openLast = false,
  });

  final List<FileEdit> edits;
  final TranscriptActions actions;

  /// Whether the last edit's diff starts open.
  final bool openLast;

  @override
  Widget build(BuildContext context) {
    final t = context.bb;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: Radii.field,
        border: Border.all(color: t.colors.borderSubtle),
      ),
      child: ClipRRect(
        borderRadius: Radii.field,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < edits.length; i++) ...[
              if (i > 0)
                SizedBox(
                  height: Stroke.hair,
                  child: ColoredBox(color: t.colors.borderSubtle),
                ),
              FileEditRow(
                edits[i],
                key: ValueKey(edits[i].id),
                bare: true,
                initiallyOpen: openLast && i == edits.length - 1,
                onReviewDiff: actions.onReviewDiff == null
                    ? null
                    : () => actions.onReviewDiff!(edits[i]),
                onUndo: actions.onUndo == null
                    ? null
                    : () => actions.onUndo!(edits[i]),
                onOpen: actions.onOpenFile == null
                    ? null
                    : () => actions.onOpenFile!(edits[i]),
                openEveryEdit: actions.openEveryEdit,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
