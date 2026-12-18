import 'package:agent_kit/agent_kit.dart';
import 'package:agent_kit_core/agent_kit_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../harness.dart';

void main() {
  testWidgets('the strip names the running step and Stop cancels', (
    tester,
  ) async {
    final t0 = DateTime.utc(2026, 12, 1, 12);
    final snap = ChatSnapshot(
      chatId: 'c',
      run: RunInfo(id: 'r', startedAt: t0),
      usage: const Usage(outputTokens: 1400),
      plan: const [
        PlanItem(id: 'a', text: 'a', state: PlanItemState.done),
        PlanItem(id: 'b', text: 'b', state: PlanItemState.now),
      ],
      items: [
        ActivityGroup(
          id: 'g',
          at: t0,
          rows: const [
            ToolRow(
              id: 'r1',
              name: 'read',
              kind: ToolKind.read,
              target: 'a.ts',
              state: WorkState.done,
            ),
            ToolRow(
              id: 'r2',
              name: 'bash',
              kind: ToolKind.exec,
              target: 'npm test -- export',
            ),
          ],
        ),
      ],
    );
    var stopped = 0;
    await pumpKit(
      tester,
      inNavigator(
        LiveStrip(
          status: LiveStatus.of(snap),
          now: t0.add(const Duration(seconds: 12)),
          onStop: () => stopped++,
        ),
      ),
    );
    expect(find.text('Running npm test -- export'), findsOneWidget);
    expect(find.text('12s  ·  ↓1.4k tokens  ·  Plan 1/2'), findsOneWidget);
    await tester.tap(find.byKey(LiveStrip.stopKey));
    expect(stopped, 1);
  });

  testWidgets('a retry wait counts down with the attempt', (tester) async {
    final t0 = DateTime.utc(2026, 12, 1, 12);
    final snap = ChatSnapshot(
      chatId: 'c',
      run: RunInfo(
        id: 'r',
        waitReason: 'retry',
        waitAttempt: 3,
        waitingUntil: t0.add(const Duration(seconds: 30)),
      ),
    );
    await pumpKit(
      tester,
      inNavigator(
        LiveStrip(
          status: LiveStatus.of(snap),
          now: t0.add(const Duration(seconds: 18)),
        ),
      ),
    );
    expect(find.text('Attempt 3  ·  retrying in 12s'), findsOneWidget);
  });
}
