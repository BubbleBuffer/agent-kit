// A golden crop of the composer's open model menu: its header and each
// option's detail. Light and dark, as goldens/shots/agent_composer_menu_*.png.

@Tags(['golden'])
library;

import 'dart:ui' as ui;

import 'package:agent_kit/agent_kit.dart';
import 'package:agent_kit_core/agent_kit_core.dart';
import 'package:agent_kit_gallery/gallery.dart';
import 'package:bb_ui/bb_ui.dart' show MenuList, SelectButton;
import 'package:bb_ui/tokens.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('the open model menu ${brightness.name}', (tester) async {
      final controller = GalleryController();
      addTearDown(controller.dispose);
      await tester.runAsync(controller.start);
      tester.view.physicalSize = const Size(1100, 30000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final root = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: root,
          child: WidgetsApp(
            color: const Color(0xFF000000),
            debugShowCheckedModeBanner: false,
            builder: (context, child) => BbThemeScope(
              brightness: brightness,
              density: Density.pointer,
              child: child!,
            ),
            pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
              settings: settings,
              pageBuilder: (context, _, _) => builder(context),
            ),
            home: SceneFrame(
              scene: GalleryScene.components,
              controller: controller,
              width: 1100,
              brightness: brightness,
              tall: true,
            ),
          ),
        ),
      );
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final composer = find.byType(AgentComposer).first;
      final pick = find
          .descendant(
            of: composer,
            matching: find.byWidgetPredicate(
              (w) => w is SelectButton<KitChoice>,
            ),
          )
          .last;
      await tester.tap(pick);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final rect = tester
          .getRect(find.byType(MenuList))
          .expandToInclude(tester.getRect(pick))
          .inflate(12);
      final boundary =
          root.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await tester.runAsync<ui.Image>(
        () => (boundary.debugLayer! as OffsetLayer).toImage(rect),
      );
      await expectLater(
        image,
        matchesGoldenFile(
          'goldens/shots/agent_composer_menu_${brightness.name}.png',
        ),
      );
    });
  }
}
