// The control inventory (bb_ui_testing) over the kit's main composed views:
// no action sits on two controls, and no two actions share a label or an icon.

import 'package:agent_kit/agent_kit.dart';
import 'package:bb_ui_testing/bb_ui_testing.dart';
import 'package:flutter_test/flutter_test.dart';

import 'composer/composer_harness.dart';
import 'outline/outline_harness.dart';

void main() {
  testWidgets('the composer has no redundant controls', (tester) async {
    await pumpComposer(
      tester,
      AgentComposer(
        running: true,
        models: fixtureModels,
        modelId: 'flash',
        onModelChanged: (_) {},
        workspaces: fixtureWorkspaces,
        workspaceId: 'base',
        onWorkspaceChanged: (_) {},
        refs: const [fixtureChip],
        onRemoveRef: (_) {},
        onStop: () {},
        onSubmit: (_) => true,
      ),
    );
    final inventory = takeControlInventory(tester, view: 'composer');
    expect(inventory.controls, isNotEmpty);
    expectDistinctControls(inventory);
  });

  testWidgets('an open outline card has no redundant controls', (tester) async {
    await pumpOutline(
      tester,
      outline: fixtureOutline(chapters: 1),
      count: 20,
      cardActions: (_) => [OutlineAction(label: 'File it', onSelected: () {})],
    );
    await tester.tap(keyed('outline-card-face-c0'));
    await tester.pumpAndSettle();
    final inventory = takeControlInventory(tester, view: 'outline');
    expect(inventory.controls, isNotEmpty);
    expectDistinctControls(inventory);
  });
}
