// At touch density the small controls around the transcript and composer take
// taps in an area around their drawn size: 44 dp, or the strip's height for the
// crew chips.

import 'package:agent_kit/agent_kit.dart';
import 'package:agent_kit_core/agent_kit_core.dart';
import 'package:bb_ui/tokens.dart' show Density;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'chrome/samples.dart' as s;
import 'transcript/fixtures.dart';

Future<void> _pumpTouch(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(390, 700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    WidgetsApp(
      color: const Color(0xFF000000),
      debugShowCheckedModeBanner: false,
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        pageBuilder: (context, animation, secondary) => builder(context),
      ),
      builder: (context, navigator) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: BbThemeScope(
          brightness: Brightness.light,
          density: Density.touch,
          child: navigator!,
        ),
      ),
      home: Builder(
        builder: (context) => ColoredBox(
          color: context.bb.surface,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 358, height: 700, child: child),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  const near = 20.0;

  testWidgets('touch controls take taps outside their drawn '
      'size', (tester) async {
    const ref = KitRef(kind: 'page', id: 'p1', label: 'Approval expiry');
    final vertical = [Offset(0, -near), Offset(0, near)];
    // The crew strip is 32 dp tall; its chips fill that height.
    const strip = [Offset(0, -15), Offset(0, 15)];
    final cases =
        <
          ({
            String name,
            Widget Function(VoidCallback onTap) build,
            List<(Finder, List<Offset>)> targets,
          })
        >[
          (
            name: 'Rewind from here',
            build: (onTap) => UserBubble(userMessage(), onRewind: onTap),
            targets: [(find.text('Rewind from here'), vertical)],
          ),
          (
            name: 'composer reference chip remove',
            build: (onTap) => AgentComposer(
              refs: [ref],
              onRemoveRef: (_) => onTap(),
              onSubmit: (_) => true,
            ),
            targets: [
              (
                find.byKey(const ValueKey('chip-page-p1-remove')),
                [...vertical, Offset(-near, 0), Offset(near, 0)],
              ),
            ],
          ),
          (
            name: 'crew strip chips',
            build: (onTap) => CrewStrip(
              agents: s.agents,
              jobs: s.jobs,
              now: s.now,
              agentTitle: s.agentTitle,
              onOpenAgent: (_) => onTap(),
              onOpenJob: (_) => onTap(),
            ),
            targets: [
              (find.text('Survey quota'), strip),
              (find.text('cargo test'), strip),
            ],
          ),
          (
            name:
                'text actions: compaction View, Review diff, Undo, Open '
                'full output',
            build: (onTap) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CompactionMarker(
                  const CompactionItem(id: 'm', episodesSummarized: 3),
                  onView: onTap,
                ),
                FileEditRow(modifiedEdit(), onReviewDiff: onTap, onUndo: onTap),
                ExecOutput(
                  output: const ToolOutput(text: 'ok\n'),
                  exitCode: 0,
                  onOpenFull: onTap,
                ),
              ],
            ),
            targets: [
              (find.text('View'), vertical),
              (find.text('Review diff'), vertical),
              (find.text('Undo'), vertical),
              (find.text('Open full output'), vertical),
            ],
          ),
          (
            name: 'Jump to latest',
            build: (onTap) => Align(
              alignment: Alignment.topLeft,
              child: JumpToLatestButton(onTap: onTap),
            ),
            targets: [(find.text('Jump to latest'), vertical)],
          ),
          (
            name: 'user message context chip',
            build: (onTap) =>
                UserBubble(userMessage(), onRefTap: (_) => onTap()),
            targets: [(find.text('usage/mod.rs'), vertical)],
          ),
        ];

    for (final c in cases) {
      var calls = 0;
      await _pumpTouch(tester, c.build(() => calls++));
      var expected = 0;
      for (final (target, offsets) in c.targets) {
        await tester.ensureVisible(target);
        await tester.pump();
        final center = tester.getCenter(target);
        for (final offset in offsets) {
          await tester.tapAt(center + offset);
          await tester.pump();
          expected++;
        }
      }
      expect(calls, expected, reason: c.name);
    }
  });

  testWidgets('row headers and question tabs open from 20 dp away', (
    tester,
  ) async {
    await _pumpTouch(
      tester,
      SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FileEditRow(modifiedEdit()),
            ActivityGroupView(toolRowsGroup()),
          ],
        ),
      ),
    );
    await tester.tapAt(
      tester.getCenter(find.text('Edited usage/mod.rs')) + const Offset(0, 20),
    );
    await tester.pump();
    expect(find.byType(DiffView), findsOneWidget);
    final line = find.textContaining('Read');
    await tester.tapAt(tester.getCenter(line.first) + const Offset(0, 20));
    await tester.pump();
    expect(find.text('usage/mod.rs'), findsOneWidget);
  });
}
