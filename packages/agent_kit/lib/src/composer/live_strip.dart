// LiveStrip: what the agent is doing now, one bordered line above the composer
// (`.strip` in the mockup). A running mark and the current step, then the
// elapsed time, the output tokens and the plan step in muted ink, and the
// Stop button at the right. It shows only while a turn runs.

import 'dart:async';
import 'dart:math' as math;

import 'package:agent_kit_core/agent_kit_core.dart';
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import '../status/status.dart';
import '../theme/theme.dart';
import '../transcript/transcript_support.dart' show formatDuration;

class _StopIntent extends Intent {
  const _StopIntent();
}

/// What a [LiveStrip] says. Every part but [step] is optional and left out
/// when null.
@immutable
class LiveStatus {
  /// Creates a status.
  const LiveStatus({
    required this.step,
    this.startedAt,
    this.outputTokens,
    this.planDone,
    this.planTotal,
    this.waitUntil,
    this.attempt,
    this.retrying = false,
  });

  /// Reads the status of a running turn from [snap]: the newest running tool
  /// (or "Thinking…"), or what the turn waits for; "Working" otherwise.
  factory LiveStatus.of(ChatSnapshot snap) {
    final plan = snap.plan;
    final run = snap.run;
    final waiting = run != null && run.isWaiting;
    return LiveStatus(
      step: waiting
          ? (run.waitReason == 'retry'
                ? 'Retrying'
                : 'Waiting for ${run.waitReason ?? 'quota'}')
          : _stepOf(snap),
      waitUntil: waiting ? run.waitingUntil : null,
      attempt: waiting ? run.waitAttempt : null,
      retrying: waiting && run.waitReason == 'retry',
      startedAt: snap.run?.startedAt,
      outputTokens: snap.usage?.outputTokens,
      planDone: plan.isEmpty
          ? null
          : plan.where((p) => p.state == PlanItemState.done).length,
      planTotal: plan.isEmpty ? null : plan.length,
    );
  }

  /// The current step, for example "Running npm test".
  final String step;

  /// When the turn started; the strip counts the time since.
  final DateTime? startedAt;

  /// Output tokens of the chat so far.
  final int? outputTokens;

  /// Plan steps done and in all.
  final int? planDone, planTotal;

  /// While the run waits: when it goes on, and (for a retry) which try is
  /// next.
  final DateTime? waitUntil;
  final int? attempt;

  /// Whether the wait is a retry, which reads "Attempt 2 · retrying in 12s".
  final bool retrying;

  /// [step] with the countdown to [waitUntil] at [now], when the run waits.
  String stepAt(DateTime now) {
    final until = waitUntil;
    if (until == null) return step;
    final left = math.max(0, until.difference(now).inSeconds);
    final time = left < 60 ? '${left}s' : '${left ~/ 60}m ${left % 60}s';
    if (!retrying) return '$step  ·  resumes in $time';
    final n = attempt;
    return n == null ? 'Retrying in $time' : 'Attempt $n  ·  retrying in $time';
  }

  static String _stepOf(ChatSnapshot snap) {
    if (snap.pendingApprovals.isNotEmpty) return 'Waiting for approval';
    if (snap.pendingQuestions.isNotEmpty) return 'Waiting for your answer';
    for (final item in snap.items.reversed) {
      if (item is! ActivityGroup) continue;
      for (final row in item.rows.reversed) {
        if (row is ToolRow && row.state == WorkState.running) {
          final target = (row.target ?? row.name).trim().split('\n').first;
          final verb = switch (row.kind) {
            ToolKind.read => 'Reading',
            ToolKind.search => 'Searching',
            ToolKind.exec => 'Running',
            ToolKind.edit => 'Editing',
            ToolKind.write => 'Writing',
            ToolKind.web => 'Fetching',
            ToolKind.other => null,
          };
          if (verb == null) return target;
          return target.isEmpty ? verb : '$verb $target';
        }
        if (row is ThinkingRow && row.streaming) return 'Thinking…';
      }
      break;
    }
    return 'Working';
  }
}

/// The live strip. See the library comment.
class LiveStrip extends StatefulWidget {
  /// Creates a strip.
  const LiveStrip({super.key, required this.status, this.onStop, this.now});

  /// The key of the Stop button.
  static const stopKey = ValueKey<String>('live-strip-stop');

  /// What to say.
  final LiveStatus status;

  /// Stop was pressed; the button is drawn disabled when null.
  final VoidCallback? onStop;

  /// Replaces the wall clock (tests, the gallery); the time then stands still.
  final DateTime? now;

  @override
  State<LiveStrip> createState() => _LiveStripState();
}

class _LiveStripState extends State<LiveStrip> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(LiveStrip old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.now == null &&
        (widget.status.startedAt != null || widget.status.waitUntil != null)) {
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.bb;
    final s = widget.status;
    final started = s.startedAt;
    final now = widget.now ?? DateTime.now();
    final step = s.stepAt(now);
    final tokens = s.outputTokens;
    final meta = <String>[
      if (started != null)
        formatDuration(math.max(0, now.difference(started).inMilliseconds)),
      if (tokens != null && tokens > 0) '↓${_tokens(tokens)} tokens',
      if (s.planDone != null && s.planTotal != null)
        'Plan ${s.planDone}/${s.planTotal}',
    ];
    final metaStyle = ts(t.typeScale.uiSmall, t.muted);
    return Actions(
      actions: {
        _StopIntent: IntentAction<_StopIntent>(
          (_, _) => widget.onStop?.call(),
          enabled: (_) => widget.onStop != null,
        ),
      },
      child: Semantics(
        container: true,
        liveRegion: true,
        label: step,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: Radii.field,
            border: Border.all(color: t.colors.borderSubtle),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: ControlSize.xl.height),
            child: Padding(
              padding: const EdgeInsets.only(left: Space.sm),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            const StatusMark(ChatStatus.running),
                            const Gap(Space.xs),
                            Expanded(
                              child: Text(
                                step,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ts(
                                  t.typeScale.ui,
                                  t.ink,
                                  weight: Weight.strong,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (meta.isNotEmpty)
                          Text(
                            meta.join('  ·  '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: metaStyle,
                          ),
                      ],
                    ),
                  ),
                  const IconBtn(
                    Ico.square,
                    key: LiveStrip.stopKey,
                    size: ControlSize.xl,
                    glyph: IconSize.sm,
                    semanticLabel: 'Stop',
                    intent: _StopIntent(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _tokens(int n) =>
      n < 1000 ? '$n' : '${(n / 1000).toStringAsFixed(1)}k';
}
