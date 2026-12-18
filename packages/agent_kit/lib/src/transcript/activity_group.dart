// The activity group (`.activity` in the mockup): one summary line
// ("Worked 48s · thought 6s · 7 tool calls") that opens into evidence rows
// (think, read, grep, exec, spawn), each with a right-aligned meta. One row is
// open at a time. A row that opens has a chevron: a tool call opens into its
// whole target, arguments and clamped output, a thinking row into its
// reasoning text when the backend sends it.

import 'dart:convert';
import 'dart:math' as math;

import 'package:agent_kit_core/agent_kit_core.dart'
    show
        ActivityGroup,
        ActivityRow,
        ChatStatus,
        SpawnRow,
        ThinkingRow,
        ToolKind,
        ToolRow,
        WorkState;
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import '../composer/composer_parts.dart' show TouchArea, shortenPath;
import '../status/status.dart';
import '../theme/kit_tokens.dart';
import '../theme/theme.dart';
import 'exec_output.dart';
import 'transcript_support.dart';

/// Builds the summary line of a group; see [activitySummary].
typedef ActivitySummaryBuilder = String Function(ActivityGroup group);

/// The summary line of [group], from verb counts: "Searched 2× · Read 3
/// files · Ran 1 command · 1 failed". Time parts are appended only when the
/// backend sent durations: "· Worked 48s". Thinking is not counted here: it
/// has its own line above the group ([ThoughtLine]). A group with no calls
/// reads "Working" while it runs, "Worked" (with its time) after. A host that
/// wants other wording passes its own [ActivitySummaryBuilder].
String activitySummary(ActivityGroup group) {
  final tools = group.rows.whereType<ToolRow>().toList();
  int count(bool Function(ToolRow) test) => tools.where(test).length;
  String files(int n, String verb) => '$verb $n ${n == 1 ? 'file' : 'files'}';
  final searched = count((r) => r.kind == ToolKind.search);
  final read = count((r) => r.kind == ToolKind.read);
  final edited = count(
    (r) => r.kind == ToolKind.edit || r.kind == ToolKind.write,
  );
  final ran = count((r) => r.kind == ToolKind.exec);
  final web = count((r) => r.kind == ToolKind.web);
  final other = count((r) => r.kind == ToolKind.other);
  final spawned = group.spawns;
  final failed = count((r) => r.state == WorkState.failed);
  final parts = <String>[
    if (searched > 0) 'Searched $searched×',
    if (read > 0) files(read, 'Read'),
    if (edited > 0) files(edited, 'Edited'),
    if (ran > 0) 'Ran $ran ${ran == 1 ? 'command' : 'commands'}',
    if (web > 0) 'Looked up $web×',
    if (spawned > 0) 'Started $spawned ${spawned == 1 ? 'agent' : 'agents'}',
    if (other > 0) '$other other ${other == 1 ? 'call' : 'calls'}',
    if (failed > 0) '$failed failed',
  ];
  final ms = group.isRunning ? null : activityElapsedMs(group);
  if (parts.isEmpty) {
    parts.add(
      group.isRunning
          ? 'Working'
          : ms == null
          ? 'Worked'
          : 'Worked ${formatDuration(ms)}',
    );
  } else if (ms != null) {
    parts.add('Worked ${formatDuration(ms)}');
  }
  return parts.join(' · ');
}

/// How long [group] took, from its start to its last finished tool; null
/// without times.
int? activityElapsedMs(ActivityGroup group) {
  DateTime? start = group.at;
  DateTime? end;
  for (final row in group.rows.whereType<ToolRow>()) {
    final s = row.startedAt;
    final e = row.endedAt;
    if (s != null && (start == null || s.isBefore(start))) start = s;
    if (e != null && (end == null || e.isAfter(end))) end = e;
  }
  if (start == null || end == null) return null;
  final ms = end.difference(start).inMilliseconds;
  return ms < 0 ? null : ms;
}

class ActivityGroupView extends StatefulWidget {
  const ActivityGroupView(
    this.group, {
    super.key,
    this.initiallyOpen,
    this.initiallyOpenRow,
    this.onOpenOutput,
    this.onOpenChild,
    this.summaryOf,
    this.footer,
    this.finishedOpen = false,
  });

  final ActivityGroup group;

  /// Whether the evidence starts open, whatever the group's state. Without
  /// it a running group is open and a finished one follows [finishedOpen].
  final bool? initiallyOpen;

  /// Whether a finished group shows its rows. A running group stays open;
  /// when it finishes it follows this, and a change applies to every group
  /// the person has not opened or closed themselves.
  final bool finishedOpen;

  /// The id of the row that starts open.
  final String? initiallyOpenRow;

  /// "Open full output" of an exec row.
  final ValueChanged<ToolRow>? onOpenOutput;

  /// A spawn row was tapped; gets the child's id.
  final ValueChanged<String>? onOpenChild;

  /// Replaces the summary line (see [activitySummary], the default).
  final ActivitySummaryBuilder? summaryOf;

  /// Shown under the rows while the group is open (a host's own disclosure,
  /// such as "Show code").
  final Widget? footer;

  @override
  State<ActivityGroupView> createState() => _ActivityGroupViewState();
}

class _ActivityGroupViewState extends State<ActivityGroupView> {
  /// What the person chose by tapping the summary; null until they do.
  bool? _toggled;

  bool get _open =>
      _toggled ??
      widget.initiallyOpen ??
      (widget.group.isRunning || widget.finishedOpen);

  late String? _openRow = widget.initiallyOpenRow;

  late bool _thoughtOpen = widget.group.rows.any(
    (r) => r is ThinkingRow && r.id == widget.initiallyOpenRow,
  );

  @override
  Widget build(BuildContext context) {
    final t = context.bb;
    final group = widget.group;
    final compact = sizeClassOf(context).isCompact;
    final summary = (widget.summaryOf ?? activitySummary)(group);
    // Thinking is not a tool call: it gets its own line above the group.
    final thoughts = group.rows.whereType<ThinkingRow>().toList();
    final rows = group.rows.where((r) => r is! ThinkingRow).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (thoughts.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(bottom: rows.isEmpty ? 0 : Space.xs),
            child: ThoughtLine(
              thoughts,
              open: _thoughtOpen,
              onToggle: () => setState(() => _thoughtOpen = !_thoughtOpen),
            ),
          ),
        if (rows.isNotEmpty) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: Transform.translate(
              offset: const Offset(-6, 0),
              child: Semantics(
                button: true,
                expanded: _open,
                label: summary,
                excludeSemantics: true,
                child: TouchArea(
                  minHeight: isTouch(context) ? ControlSize.xl.height : 0,
                  child: Hover(
                    onTap: () => setState(() => _toggled = !_open),
                    lift: 0,
                    padding: EdgeInsets.symmetric(
                      horizontal: Space.xs,
                      vertical: isTouch(context) ? Space.sm : Space.xs,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DisclosureChevron(open: _open),
                        const Gap(Space.xs),
                        Flexible(
                          child: Text(
                            summary,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ts(t.typeScale.uiSmall, t.faint),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.only(top: Space.hair, left: Space.xs),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: t.colors.borderSubtle),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.only(left: Space.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final row in rows)
                        EvidenceRow(
                          key: ValueKey(row.id),
                          row: row,
                          compact: compact,
                          open: _openRow == row.id,
                          onToggle: () => setState(
                            () => _openRow = _openRow == row.id ? null : row.id,
                          ),
                          onOpenOutput: widget.onOpenOutput,
                          onOpenChild: widget.onOpenChild,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          if (_open && widget.footer != null)
            Padding(
              padding: const EdgeInsets.only(top: Space.hair, left: Space.lg),
              child: widget.footer,
            ),
        ],
      ],
    );
  }
}

/// The thinking of a group as its own muted line: "Thought for 6s" with a
/// chevron, closed. Open, it shows the reasoning text. While thinking streams
/// it reads "Thinking…". Without text there is nothing to open.
class ThoughtLine extends StatelessWidget {
  const ThoughtLine(
    this.rows, {
    super.key,
    required this.open,
    required this.onToggle,
  });

  final List<ThinkingRow> rows;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final t = context.bb;
    final streaming = rows.any((r) => r.streaming);
    final ms = rows.fold<int>(0, (n, r) => n + (r.durationMs ?? 0));
    final text = [
      for (final r in rows)
        if ((r.text ?? '').trim().isNotEmpty) r.text!.trim(),
    ].join('\n\n');
    final label = streaming
        ? 'Thinking…'
        : ms > 0
        ? 'Thought for ${formatDuration(ms)}'
        : 'Thought';
    final canOpen = text.isNotEmpty;
    final line = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon20(Ico.sparkles, size: IconSize.xs, color: t.muted),
        const Gap(Space.xs),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ts(t.typeScale.uiSmall, t.muted, weight: Weight.regular),
          ),
        ),
        if (canOpen) ...[const Gap(Space.xs), DisclosureChevron(open: open)],
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Semantics(
            button: canOpen,
            expanded: canOpen ? open : null,
            label: label,
            excludeSemantics: true,
            child: canOpen
                ? Hover(
                    onTap: onToggle,
                    lift: 0,
                    padding: EdgeInsets.symmetric(
                      vertical: isTouch(context) ? Space.sm : Space.xxs,
                    ),
                    child: line,
                  )
                : line,
          ),
        ),
        if (open && canOpen)
          Padding(
            padding: const EdgeInsets.only(top: Space.xxs, left: Space.xs),
            child: Text(
              text,
              style: ts(t.typeScale.ui, t.muted, weight: Weight.regular),
            ),
          ),
      ],
    );
  }
}

/// One evidence row: a chevron when the row opens, a mono verb, the target and
/// a right-aligned meta. A row opens when it has a body: a tool call's
/// arguments or output, a thinking row's reasoning text. Open, a tool row shows
/// its whole target on its own line, then the arguments, then the output.
/// A spawn row opens the child chat instead and has no chevron.
class EvidenceRow extends StatelessWidget {
  const EvidenceRow({
    super.key,
    required this.row,
    this.compact = false,
    this.open = false,
    this.onToggle,
    this.onOpenOutput,
    this.onOpenChild,
  });

  final ActivityRow row;
  final bool compact;
  final bool open;
  final VoidCallback? onToggle;
  final ValueChanged<ToolRow>? onOpenOutput;
  final ValueChanged<String>? onOpenChild;

  /// The chevron's slot, kept empty on rows that do not open so the verbs
  /// line up.
  static final _chevronSlot = IconSize.md.px;

  @override
  Widget build(BuildContext context) {
    final t = context.bb;
    final spec = _specOf(row);
    final expandable = spec.canOpen;
    final tap = switch (row) {
      SpawnRow(:final childId) =>
        onOpenChild == null ? null : () => onOpenChild!(childId),
      _ => expandable ? onToggle : null,
    };
    final metaStyle = ts(t.typeScale.uiSmall, t.faint);
    final meta = spec.meta(context, metaStyle);
    final targetStyle = ts(t.typeScale.uiSmall, open ? t.ink : t.muted);
    final verbWidth = compact
        ? KitSizes.activityVerbCompact
        : KitSizes.activityVerb;
    // One line of the row's text; the row centres it in its minimum height.
    final lineHeight = t.typeScale.uiSmall.line;
    final rowHeight = isTouch(context)
        ? ControlSize.lg.height
        : KitSizes.activityRow;
    final showWhole = open && row is ToolRow;
    Widget? body;
    if (open && spec.body != null) {
      body = Padding(
        padding: EdgeInsets.fromLTRB(
          // Under the target; under the verb on a phone.
          Space.xs + _chevronSlot + (compact ? 0 : verbWidth + Space.sm),
          Space.hair,
          0,
          Space.sm,
        ),
        child: spec.body!(context),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: tap != null,
          expanded: expandable ? open : null,
          label: '${spec.verb} ${spec.target}',
          excludeSemantics: true,
          child: Hover(
            onTap: tap,
            lift: 0,
            padding: const EdgeInsets.symmetric(
              horizontal: Space.xs,
              vertical: Space.xxs,
            ),
            child: Padding(
              // Centres a one-line row in its minimum height.
              padding: EdgeInsets.symmetric(
                vertical: (rowHeight - lineHeight) / 2,
              ),
              child: LayoutBuilder(
                builder: (context, box) {
                  final chevron = SizedBox(
                    width: _chevronSlot,
                    height: lineHeight,
                    child: expandable && tap != null
                        ? Align(
                            alignment: Alignment.centerLeft,
                            child: DisclosureChevron(
                              open: open,
                              size: IconSize.xs,
                            ),
                          )
                        : null,
                  );
                  final verbStyle = monoStyle(t.typeScale.codeSmall, t.faint);
                  final targetText = Text(
                    showWhole ? spec.openTarget : spec.target,
                    maxLines: showWhole ? null : 1,
                    overflow: showWhole
                        ? TextOverflow.visible
                        : TextOverflow.ellipsis,
                    style: targetStyle,
                  );
                  // On a phone a name wider than its column takes the first
                  // line with the result; the text goes below it, from the
                  // name's left edge, across the whole width.
                  final stacked =
                      compact &&
                      spec.target != spec.verb &&
                      _textWidth(context, spec.verb, verbStyle) > verbWidth;
                  if (stacked) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            chevron,
                            Expanded(
                              child: Text(
                                spec.verb,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: verbStyle,
                              ),
                            ),
                            if (meta != null) ...[const Gap(Space.sm), meta],
                          ],
                        ),
                        Padding(
                          padding: EdgeInsets.only(left: _chevronSlot),
                          child: targetText,
                        ),
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      chevron,
                      // The verb keeps its whole name (a tool's own name can
                      // be long); the target gives way to it.
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          minWidth: verbWidth,
                          maxWidth: math.max(
                            verbWidth,
                            box.maxWidth * KitSizes.activityVerbShare,
                          ),
                        ),
                        child: Text(
                          spec.verb,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: verbStyle,
                        ),
                      ),
                      const Gap(Space.sm),
                      Expanded(child: targetText),
                      if (meta != null) ...[const Gap(Space.sm), meta],
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        ?body,
      ],
    );
  }

  static double _textWidth(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    return painter.width;
  }

  _RowSpec _specOf(ActivityRow row) => switch (row) {
    final ThinkingRow r => _thinking(r),
    final ToolRow r => _tool(r),
    final SpawnRow r => _RowSpec(
      verb: 'spawn',
      target: r.task,
      meta: (context, style) =>
          Text('child ${_shortId(r.childId)}', maxLines: 1, style: style),
    ),
  };

  _RowSpec _thinking(ThinkingRow r) {
    final text = r.text?.trim() ?? '';
    final hasText = text.isNotEmpty;
    final ms = r.durationMs;
    return _RowSpec(
      verb: 'think',
      target: hasText
          ? _firstLine(text)
          : r.streaming
          ? 'Thinking…'
          : 'Thought',
      meta: (context, style) {
        if (r.streaming) return const StatusMark(ChatStatus.running);
        if (ms == null) return null;
        return Text(formatDuration(ms), maxLines: 1, style: style);
      },
      canOpen: hasText,
      body: hasText
          ? (context) {
              final t = context.bb;
              return Text(
                text,
                style: ts(t.typeScale.ui, t.muted, weight: Weight.regular),
              );
            }
          : null,
    );
  }

  _RowSpec _tool(ToolRow r) {
    final exit = r.exitCode;
    final output = r.output;
    final hasOutput = output != null && output.text.isNotEmpty;
    final parsed = _toolArguments(r.arguments);
    final hasArguments = parsed != null && !parsed.isEmpty;
    // A target the backend sent is shown as it came. Without one the row shows
    // the one argument that matters (or short key and value pairs); the whole
    // arguments open under the row, formatted.
    final given = r.target != null;
    final primary = given ? null : parsed?.primary;
    final pairs = given || primary != null ? null : parsed?.pairs;
    final target =
        r.target ??
        primary?.shown ??
        pairs ??
        (parsed != null && parsed.text == null && parsed.entries.isEmpty
            ? r.name
            : r.arguments ?? r.name);
    final whole = primary?.whole ?? target;
    // Arguments that are plain text are the target, shown above in full.
    final arguments = !given && parsed?.text != null ? null : parsed;
    final shown = r.kind == ToolKind.exec
        ? arguments?.without(whole)
        : arguments;
    final showArguments = shown != null && !shown.isEmpty;
    return _RowSpec(
      verb: switch (r.kind) {
        ToolKind.read => 'read',
        ToolKind.search => 'grep',
        ToolKind.exec => 'exec',
        ToolKind.edit => 'edit',
        ToolKind.write => 'write',
        ToolKind.web => 'web',
        ToolKind.other => r.name,
      },
      target: target,
      whole: whole,
      meta: (context, style) {
        final t = context.bb;
        if (exit != null && exit != 0) {
          return Text(
            'exit $exit',
            maxLines: 1,
            style: style.copyWith(color: t.dangerInk),
          );
        }
        return switch (r.state) {
          WorkState.running => StatusMark(
            ChatStatus.running,
            label: r.meta ?? 'running',
          ),
          WorkState.failed || WorkState.timedOut => StatusMark(
            ChatStatus.failed,
            label: r.meta ?? 'failed',
          ),
          WorkState.cancelled => StatusMark(
            ChatStatus.idle,
            label: r.meta ?? 'cancelled',
          ),
          WorkState.done || WorkState.waitingForAnswer || WorkState.idle =>
            r.meta == null ? null : Text(r.meta!, maxLines: 1, style: style),
        };
      },
      canOpen: hasArguments || hasOutput,
      body: showArguments || hasOutput
          ? (context) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showArguments) _ArgumentLines(shown),
                if (showArguments && hasOutput) const Gap(Space.xs),
                if (hasOutput)
                  ExecOutput(
                    output: output,
                    exitCode: exit,
                    command: r.kind == ToolKind.exec ? whole : null,
                    onOpenFull: onOpenOutput == null
                        ? null
                        : () => onOpenOutput!(r),
                  ),
              ],
            )
          : null,
    );
  }

  static String _firstLine(String text) {
    final line = text.split('\n').firstWhere((l) => l.trim().isNotEmpty);
    return line.trim();
  }

  static String _shortId(String id) =>
      id.length <= 6 ? id : id.substring(id.length - 4);
}

class _RowSpec {
  const _RowSpec({
    required this.verb,
    required this.target,
    required this.meta,
    this.whole,
    this.canOpen = false,
    this.body,
  });

  final String verb;
  final String target;

  /// The whole of what [target] shortens, when it does.
  final String? whole;
  String get openTarget => whole ?? target;
  final Widget? Function(BuildContext context, TextStyle style) meta;

  /// Whether the row has something to open into (shown with a chevron).
  final bool canOpen;

  /// What shows under the row when it is open; null when the open row only
  /// shows its whole target.
  final Widget Function(BuildContext context)? body;
}

/// A tool call's arguments for display: the entries of a JSON object, or the
/// text as given when it is not one.
class _ToolArguments {
  const _ToolArguments.entries(this.entries) : text = null;
  const _ToolArguments.text(String this.text) : entries = const [];

  /// One `(key, value)` per member of the JSON object; a value that is not a
  /// string is its JSON.
  final List<(String, String)> entries;

  /// The arguments that are not a JSON object.
  final String? text;

  bool get isEmpty => text == null && entries.isEmpty;

  /// Without the members whose value is [target] (an exec row's command).
  _ToolArguments without(String target) => text != null
      ? (text!.trim() == target.trim()
            ? const _ToolArguments.entries([])
            : this)
      : _ToolArguments.entries([
          for (final e in entries)
            if (e.$2.trim() != target.trim()) e,
        ]);

  /// The one argument that says what the call acts on, from a small table of
  /// common names; null when the call has none of them with a value.
  ({String shown, String whole})? get primary {
    for (final name in _primaryNames) {
      for (final (key, value) in entries) {
        if (_normal(key) != name) continue;
        final whole = value.trim();
        if (whole.isEmpty) continue;
        final path = _pathNames.contains(name) ? shortenPath(whole) : '';
        return (shown: path.isEmpty ? _oneLine(whole) : path, whole: whole);
      }
    }
    return null;
  }

  /// Short key and value pairs, for a call whose argument names are not in
  /// the table; null when there are none.
  String? get pairs {
    final parts = [
      for (final (key, value) in entries)
        if (value.trim().isNotEmpty) '$key: ${_clip(_oneLine(value))}',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }
}

/// The argument names that say what a call acts on, most telling first,
/// written without case, `_` or `-` (`file_path` is `filepath`).
const _primaryNames = [
  'command',
  'cmd',
  'pattern',
  'regex',
  'query',
  'q',
  'url',
  'uri',
  'path',
  'filepath',
  'file',
  'filename',
];

/// The names in [_primaryNames] that hold a file path.
const _pathNames = {'path', 'filepath', 'file', 'filename'};

String _normal(String key) => key.toLowerCase().replaceAll(RegExp(r'[_-]'), '');

String _oneLine(String text) => text.trim().replaceAll(RegExp(r'\s+'), ' ');

/// A value of a key and value pair, cut to a few words.
String _clip(String text) =>
    text.length <= 32 ? text : '${text.substring(0, 31)}…';

/// Reads the arguments string of a tool row; null when there are none.
_ToolArguments? _toolArguments(String? raw) {
  final text = raw?.trim();
  if (text == null || text.isEmpty) return null;
  Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    return _ToolArguments.text(text);
  }
  if (decoded is! Map) return _ToolArguments.text(text);
  return _ToolArguments.entries([
    for (final e in decoded.entries)
      ('${e.key}', e.value is String ? e.value as String : jsonEncode(e.value)),
  ]);
}

/// The arguments of an open tool row: small mono key/value lines, or the text.
class _ArgumentLines extends StatelessWidget {
  const _ArgumentLines(this.arguments);

  final _ToolArguments arguments;

  @override
  Widget build(BuildContext context) {
    final t = context.bb;
    final spec = t.typeScale.codeSmall;
    final key = monoStyle(spec, t.faint);
    final value = monoStyle(spec, t.ink);
    final text = arguments.text;
    if (text != null) return Text(text, style: value);
    return Table(
      columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth()},
      children: [
        for (final (k, v) in arguments.entries)
          TableRow(
            children: [
              Padding(
                padding: const EdgeInsets.only(
                  right: Space.md,
                  bottom: Space.hair,
                ),
                child: Text(k, style: key),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: Space.hair),
                child: Text(v, style: value),
              ),
            ],
          ),
      ],
    );
  }
}
