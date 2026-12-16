// What a phone-width pane needs: every approval button shows its whole label
// at a touch height, the composer's actions share one row with 48 dp touch
// areas, a tool's name stays whole while its target gives way, and a narrow
// header drops what is decorative before the title or the status.

import 'package:agent_kit/agent_kit.dart';
import 'package:agent_kit/src/composer/composer_parts.dart'
    show KitButton, TouchArea;
import 'package:agent_kit/src/status/status.dart' show statusLabel;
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

  testWidgets('Steer/Queue, Stop and Send share one row, each with a 48 dp '
      'touch area around a normal-height control', (tester) async {
    var stopped = 0;
    for (final width in [360.0, 390.0]) {
      await pumpComposer(
        tester,
        AgentComposer(
          running: true,
          onSubmit: (_) => true,
          onStop: () => stopped++,
        ),
        width: width,
      );
      final areas = find.byType(TouchArea);
      expect(areas, findsNWidgets(3), reason: '$width');
      final rects = [for (var i = 0; i < 3; i++) tester.getRect(areas.at(i))];
      for (final r in rects) {
        expect(r.height, greaterThanOrEqualTo(touchTarget), reason: '$width');
        expect(r.top, rects.first.top, reason: 'one row at $width');
      }
      for (var i = 1; i < rects.length; i++) {
        expect(rects[i].left, greaterThanOrEqualTo(rects[i - 1].right));
      }
      // The drawn controls stay below the touch area.
      expect(
        tester.getSize(find.byType(ComposerModeToggle)).height,
        lessThan(touchTarget),
      );
    }
    // A tap in the area above the Stop button's drawn rect still stops.
    final stop = tester.getRect(find.text('Stop'));
    await tester.tapAt(Offset(stop.center.dx, stop.top - 14));
    expect(stopped, 1);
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

  testWidgets('a narrow header fits the status whole, else keeps the label '
      'of the two that need you and the mark of the others', (tester) async {
    final semantics = tester.ensureSemantics();
    const long = 'SQLite WAL growth on long runs';
    for (final width in [360.0, 390.0]) {
      for (final status in [
        ChatStatus.needsYou,
        ChatStatus.failed,
        ChatStatus.running,
        ChatStatus.done,
      ]) {
        final label = statusLabel(status);
        final keepsLabel =
            status == ChatStatus.needsYou || status == ChatStatus.failed;
        for (final title in ['Fix quota bar', long]) {
          await pumpChrome(
            tester,
            Align(
              alignment: Alignment.topCenter,
              child: ChatHeader(
                chat: ChatSummary(id: 'x', title: title, status: status),
                usage: s.usage,
                onToggleWorkspace: () {},
                menuItems: [ChromeMenuItem('Rename', () {})],
              ),
            ),
            size: Size(width, 200),
          );
          final reason = '$status "$title" $width';
          // Whatever shows, the status is still said to semantics.
          expect(find.bySemanticsLabel(label), findsOneWidget, reason: reason);
          // The two that need you keep their label at any title length; the
          // others show it too while title and status fit.
          if (keepsLabel || title != long) {
            expect(find.text(label), findsOneWidget, reason: reason);
          }
          if (title != long) {
            expect(_cut(tester, find.text(title)), isFalse, reason: reason);
          }
        }
      }
    }
    semantics.dispose();
  });
}
