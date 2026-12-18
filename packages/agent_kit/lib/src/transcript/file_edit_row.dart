// The files/edit row (Scratch's AgentEditRow, `.edit-row` in the mockup):
// "Edited usage/mod.rs +8 −3" with Review diff and Undo, opening into the
// diff.

import 'dart:async' show FutureOr;

import 'package:agent_kit_core/agent_kit_core.dart' show FileChange, FileEdit;
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import '../shared/run_intent.dart';
import '../theme/kit_tokens.dart';
import '../theme/theme.dart';
import 'diff_view.dart';
import 'transcript_support.dart';

class FileEditRow extends StatefulWidget {
  const FileEditRow(
    this.edit, {
    super.key,
    this.initiallyOpen = false,
    this.onReviewDiff,
    this.onUndo,
    this.onOpen,
    this.openEveryEdit = false,
    this.bare = false,
    this.contextLines = 3,
  });

  final FileEdit edit;

  /// Whether the diff starts open.
  final bool initiallyOpen;

  /// "Review diff" (a modified or deleted file).
  final VoidCallback? onReviewDiff;

  /// "Undo"; shown while the edit is undoable and not yet undone. The row
  /// reads "Undoing…" until the returned future completes (a second press does
  /// nothing meanwhile) and "Undo failed" next to Undo if it throws.
  final FutureOr<void> Function()? onUndo;

  /// "Open" (a created file; every edit with [openEveryEdit]).
  final VoidCallback? onOpen;

  /// Show "Open" on modified and deleted files too, beside Review diff.
  final bool openEveryEdit;

  /// Draws no border of its own, for a row inside an [EditsCard].
  final bool bare;

  /// Unchanged lines kept around each change in the open diff; "Show full
  /// diff" shows the rest. Null shows the whole diff.
  final int? contextLines;

  @override
  State<FileEditRow> createState() => _FileEditRowState();
}

class _FileEditRowState extends State<FileEditRow> {
  late bool _open = widget.initiallyOpen;
  bool _undoing = false, _undoFailed = false, _full = false;
  String? _refusal;

  Future<void> _undo() async {
    final undo = widget.onUndo;
    if (undo == null || _undoing) return;
    setState(() {
      _undoing = true;
      _undoFailed = false;
      _refusal = null;
    });
    var failed = false;
    String? refusal;
    try {
      await undo();
    } on UndoRefused catch (e) {
      refusal = e.message;
    } on Object {
      failed = true;
    }
    if (mounted) {
      setState(() {
        _undoing = false;
        _undoFailed = failed;
        _refusal = refusal;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.bb;
    final edit = widget.edit;
    final diff = edit.diff;
    final compact = sizeClassOf(context).isCompact;
    final hasBody = diff.hunks.isNotEmpty;
    final open = _open && hasBody;
    final created = diff.change == FileChange.created;
    final verb = switch (diff.change) {
      FileChange.modified => 'Edited',
      FileChange.created => 'Created',
      FileChange.deleted => 'Deleted',
    };
    final path = tailPath(diff.path);
    final name = edit.label ?? (compact ? path : '$verb $path');
    final nameStyle =
        ts(
          t.typeScale.uiSmall,
          edit.undone ? t.faint : t.ink,
          weight: Weight.strong,
        ).copyWith(
          decoration: edit.undone ? TextDecoration.lineThrough : null,
          decorationColor: t.faint,
        );
    final openButton = widget.onOpen == null
        ? null
        : RunActions(
            tall: true,
            child: TextBtn(
              'Open',
              color: t.ink,
              size: ControlSize.xs,
              intent: RunIntent(widget.onOpen!),
            ),
          );
    final reviewButton = widget.onReviewDiff == null
        ? null
        : RunActions(
            tall: true,
            child: TextBtn(
              'Review diff',
              color: t.ink,
              size: ControlSize.xs,
              intent: RunIntent(widget.onReviewDiff!),
            ),
          );
    final primary = created
        ? [?openButton]
        : [?reviewButton, if (widget.openEveryEdit) ?openButton];
    final countStyle = ts(t.typeScale.uiSmall, t.ink, weight: Weight.strong);
    final added = diff.added;
    final removed = diff.removed;
    final trimTo = widget.contextLines;
    final shown = _full || trimTo == null
        ? diff
        : trimDiffContext(diff, trimTo);
    return DecoratedBox(
      decoration: widget.bare
          ? const BoxDecoration()
          : BoxDecoration(
              borderRadius: Radii.field,
              border: Border.all(color: t.colors.borderSubtle),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: ControlSize.lg.height),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.sm,
                Space.hair,
                Space.xxs,
                Space.hair,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final tight = box.maxWidth < KitSizes.editRowCounts;
                        return Semantics(
                          button: hasBody,
                          expanded: hasBody ? open : null,
                          label: '$verb ${diff.path}, +$added −$removed',
                          excludeSemantics: true,
                          child: Hover(
                            onTap: hasBody
                                ? () => setState(() => _open = !_open)
                                : null,
                            lift: 0,
                            radius: Radii.sm,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight:
                                    (isTouch(context)
                                            ? ControlSize.xl
                                            : ControlSize.md)
                                        .height,
                              ),
                              child: Row(
                                children: [
                                  if (hasBody)
                                    DisclosureChevron(
                                      open: open,
                                      size: IconSize.xs,
                                    )
                                  else
                                    const Gap(Space.md),
                                  const Gap(Space.xs),
                                  glyphIcon(
                                    created ? glyphFilePlus : glyphFilePen,
                                    size: IconSize.xs.px,
                                    color: t.colors.iconSecondary,
                                  ),
                                  const Gap(Space.xs),
                                  Flexible(
                                    child: Text(
                                      name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: nameStyle,
                                    ),
                                  ),
                                  // The counts give way on a very narrow row.
                                  if (added > 0 && !tight) ...[
                                    const Gap(Space.xs),
                                    Text(
                                      '+$added',
                                      style: countStyle.copyWith(
                                        color: t.constructiveInk,
                                      ),
                                    ),
                                  ],
                                  if (removed > 0 && !tight) ...[
                                    const Gap(Space.xs),
                                    Text(
                                      '−$removed',
                                      style: countStyle.copyWith(
                                        color: t.dangerInk,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (edit.undone)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.sm),
                      child: Text(
                        'Undone',
                        style: ts(t.typeScale.uiSmall, t.faint),
                      ),
                    )
                  else ...[
                    ...primary,
                    if (edit.undoable && widget.onUndo != null) ...[
                      if (_undoFailed)
                        Text(
                          'Undo failed',
                          style: ts(t.typeScale.uiSmall, t.dangerInk),
                        ),
                      RunActions(
                        tall: true,
                        enabled: !_undoing,
                        child: TextBtn(
                          _undoing ? 'Undoing…' : 'Undo',
                          color: t.ink,
                          size: ControlSize.xs,
                          intent: RunIntent(_undo),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
          if (_refusal != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.md,
                0,
                Space.md,
                Space.sm,
              ),
              child: Text(_refusal!, style: ts(t.typeScale.uiSmall, t.faint)),
            ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.md,
                0,
                Space.md,
                Space.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  DiffView(shown),
                  if (!identical(shown, diff))
                    Align(
                      alignment: Alignment.centerLeft,
                      child: RunActions(
                        tall: true,
                        child: TextBtn(
                          'Show full diff',
                          color: t.muted,
                          size: ControlSize.xs,
                          intent: RunIntent(() => setState(() => _full = true)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Thrown by an undo callback that the host refused on purpose (the page
/// changed since): the row shows [message] under it instead of "Undo failed".
class UndoRefused implements Exception {
  /// Creates the refusal.
  const UndoRefused(this.message);

  /// What to tell the user.
  final String message;

  @override
  String toString() => message;
}
