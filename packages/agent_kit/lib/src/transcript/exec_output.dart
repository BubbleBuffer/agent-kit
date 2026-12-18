// Tool output (`.out` in the mockup): the command after a `$`, then the last
// lines of the output (the end of a log is where a failure shows), a footer
// with the size, the exit status (in danger when it failed), "last N lines",
// "Show all N lines" and "Open full output".

import 'package:agent_kit_core/agent_kit_core.dart' show ToolOutput;
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import '../shared/run_intent.dart';
import '../theme/theme.dart';
import 'transcript_support.dart';

final _badLine = RegExp(r'\bFAILED\b|^error\b|\bpanicked at\b');

class ExecOutput extends StatefulWidget {
  const ExecOutput({
    super.key,
    required this.output,
    this.exitCode,
    this.command,
    this.clampLines = 5,
    this.onShowAll,
    this.onOpenFull,
  });

  final ToolOutput output;

  /// The process's exit code; a non-zero one shows in danger.
  final int? exitCode;

  /// The command that produced the output, shown above it after a `$`.
  final String? command;

  /// Lines shown (the last ones) until "Show all" is pressed.
  final int clampLines;

  /// "Show all N lines" was pressed. The block also opens in place.
  final VoidCallback? onShowAll;

  /// "Open full output": show the whole output somewhere else (a terminal
  /// pane). The button is hidden without it.
  final VoidCallback? onOpenFull;

  @override
  State<ExecOutput> createState() => _ExecOutputState();
}

class _ExecOutputState extends State<ExecOutput> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final t = context.bb;
    final out = widget.output;
    var lines = out.text.split('\n');
    if (lines.isNotEmpty && lines.last.isEmpty) lines.removeLast();
    final total = out.totalLines ?? lines.length;
    final clamped = !_expanded && lines.length > widget.clampLines;
    if (clamped) lines = lines.sublist(lines.length - widget.clampLines);

    final spec = t.typeScale.codeSmall;
    final base = monoStyle(spec, t.muted);
    final bad = base.copyWith(color: t.dangerInk);
    final text = Text.rich(
      TextSpan(
        children: [
          for (var i = 0; i < lines.length; i++)
            TextSpan(
              text: i == lines.length - 1 ? lines[i] : '${lines[i]}\n',
              style: _badLine.hasMatch(lines[i]) ? bad : base,
            ),
        ],
        style: base,
      ),
      softWrap: false,
    );
    final command = widget.command?.trim();
    final cmdLine = command == null || command.isEmpty
        ? null
        : Text.rich(
            TextSpan(
              children: [
                TextSpan(text: r'$ ', style: monoStyle(spec, t.faint)),
                TextSpan(text: command),
              ],
              style: monoStyle(spec, t.ink),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );
    final block = DecoratedBox(
      decoration: BoxDecoration(
        color: t.surface2,
        borderRadius: BorderRadius.circular(Radii.sm),
      ),
      child: SizedBox(
        width: double.infinity,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(
            horizontal: Space.md,
            vertical: Space.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (cmdLine != null) ...[cmdLine, const Gap(Space.xs)],
              text,
            ],
          ),
        ),
      ),
    );
    final exit = widget.exitCode;
    final failed = exit != null && exit != 0;
    final bytes = out.totalBytes;
    final metaStyle = ts(t.typeScale.uiSmall, t.faint);
    final meta = <Widget>[
      if (bytes != null) Text(formatBytes(bytes), style: metaStyle),
      if (bytes != null && failed) Text('·', style: metaStyle),
      if (failed)
        Text('exited $exit', style: metaStyle.copyWith(color: t.dangerInk)),
      if (clamped) ...[
        if (bytes != null || failed) Text('·', style: metaStyle),
        Text('last ${lines.length} lines', style: metaStyle),
      ],
    ];
    final showAllLabel = _expanded
        ? 'Show fewer lines'
        : 'Show all $total lines';
    final buttons = <Widget>[
      if (lines.isNotEmpty && (clamped || _expanded))
        RunActions(
          tall: true,
          child: TextBtn(
            showAllLabel,
            color: t.muted,
            size: ControlSize.xs,
            intent: RunIntent(() {
              setState(() => _expanded = !_expanded);
              if (_expanded) widget.onShowAll?.call();
            }),
          ),
        ),
      if (widget.onOpenFull != null)
        RunActions(
          tall: true,
          child: TextBtn(
            'Open full output',
            icon: Ico.terminal,
            color: t.muted,
            size: ControlSize.xs,
            intent: RunIntent(widget.onOpenFull!),
          ),
        ),
    ];

    return Semantics(
      container: true,
      label: 'Output, $total lines${failed ? ', exited $exit' : ''}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          block,
          if (meta.isNotEmpty || buttons.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Space.xxs),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Space.sm,
                runSpacing: Space.xxs,
                children: [
                  Wrap(spacing: Space.sm, children: meta),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: buttons,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
