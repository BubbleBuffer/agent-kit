// What a phone-width pane needs: every approval button shows its whole label
// at a touch height, the Steer/Queue switch is a touch target, a tool's name
// stays whole while its target gives way, and the chat title keeps its room
// before the status does.

import 'package:agent_kit/agent_kit.dart';
import 'package:agent_kit/src/composer/composer_parts.dart' show KitButton;
import 'package:agent_kit_core/agent_kit_core.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'chrome/chrome_harness.dart';
import 'chrome/samples.dart' as s;
import 'composer/composer_harness.dart';
import 'transcript/fixtures.dart';
import 'transcript/harness.dart';

/// Whether the text found by [finder] is cut (ellipsis).
bool _cut(WidgetTester tester, Finder finder) =>
    tester.renderObject<RenderParagraph>(finder).didExceedMaxLines;

void main() {
  // A touch target is at least 48 dp (the Material and HIG floor).
  const touchTarget = 48.0;

  testWidgets('approval buttons show their whole label at 48 dp', (
    tester,
  ) async {
    for (final width in [390.0, 300.0]) {
      await pumpComposer(
        tester,
        ApprovalBar(
          approval: fixtureApproval,
          now: fixtureNow,
          captureKeys: false,
          onDecide: (_) {},
        ),
        width: width,
      );
      for (final label in ['Approve', 'For session', 'Deny']) {
        expect(
          _cut(tester, find.text(label)),
          isFalse,
          reason: '$label $width',
        );
        final button = find.ancestor(
          of: find.text(label),
          matching: find.byType(KitButton),
        );
        expect(
          tester.getSize(button).height,
          greaterThanOrEqualTo(touchTarget),
          reason: '$label $width',
        );
      }
    }
  });

  testWidgets('the Steer and Queue segments are touch targets', (tester) async {
    await pumpComposer(
      tester,
      AgentComposer(running: true, onSubmit: (_) => true),
      width: 390,
    );
    // The switch is its segments (2 dp frame) and nothing taller.
    expect(
      tester.getSize(find.byType(ComposerModeToggle)).height,
      greaterThanOrEqualTo(touchTarget),
    );
  });

  testWidgets('a tool row keeps the tool name whole and cuts the target', (
    tester,
  ) async {
    const name = 'search_workspace_symbols';
    await pumpTranscript(
      tester,
      ActivityGroupView(
        ActivityGroup(
          id: 'g',
          at: t0,
          rows: [
            ToolRow(
              id: 't1',
              name: name,
              kind: ToolKind.other,
              target: 'maxResults 20 pattern UsageState::reconnect_snapshot',
              state: WorkState.done,
            ),
          ],
        ),
        initiallyOpen: true,
      ),
      width: 390,
    );
    expect(_cut(tester, find.text(name)), isFalse);
    expect(_cut(tester, find.textContaining('maxResults 20 pattern')), isTrue);
  });

  testWidgets('a narrow header keeps the whole title and shrinks the status', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    addTearDown(semantics.dispose);
    const title = 'Fix the quota bar on reconnect';
    await pumpChrome(
      tester,
      Align(
        alignment: Alignment.topCenter,
        child: ChatHeader(
          chat: ChatSummary(id: 'x', title: title, status: ChatStatus.needsYou),
          usage: s.usage,
          onToggleWorkspace: () {},
          menuItems: [ChromeMenuItem('Rename', () {})],
        ),
      ),
      size: const Size(390, 200),
    );
    expect(_cut(tester, find.text(title)), isFalse);
    // The pill's label gave way to its mark; the label is still in semantics.
    expect(find.text('Waiting for you'), findsNothing);
    expect(find.bySemanticsLabel('Waiting for you'), findsOneWidget);
  });
}
