// Golden screenshot of the chat pane on a short phone (412 x 230 above the
// keyboard) with a question waiting: the composer keeps its whole button row,
// the card scrolls as one. Re-render with
// `flutter test --tags golden --update-goldens` (or the CI dispatch).

@Tags(['golden'])
library;

import 'package:agent_kit/agent_kit.dart';
import 'package:agent_kit_core/fake.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'compositions_harness.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('short pane with a question, ${brightness.name}', (
      tester,
    ) async {
      final s = await playedBackend(tester);
      await pumpApp(
        tester,
        AgentChatPane(
          backend: s.backend,
          chatId: questionChatId,
          now: s.clock.now(),
        ),
        brightness: brightness,
        width: 412,
        height: 230,
      );
      await expectLater(
        find.byType(WidgetsApp),
        matchesGoldenFile(
          '../goldens/short_pane_question_${brightness.name}.png',
        ),
      );
    });
  }
}
