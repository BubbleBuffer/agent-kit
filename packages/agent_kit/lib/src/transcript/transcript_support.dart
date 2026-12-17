// Small pieces the transcript widgets share: Lucide glyphs, the text button,
// mono type without ligatures, and formatting helpers.

import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import '../shared/kit_icon.dart';
import '../shared/path_segments.dart';
import '../theme/theme.dart';

final LucideGlyph glyphChevronDown = icoGlyphs[Ico.chevronDown]!;
final LucideGlyph glyphChevronRight = icoGlyphs[Ico.chevronRight]!;
final LucideGlyph glyphCheck = icoGlyphs[Ico.check]!;
final LucideGlyph glyphTerminal = icoGlyphs[Ico.terminal]!;
final LucideGlyph glyphArrowDown = icoGlyphs[Ico.arrowDown]!;
final LucideGlyph glyphFileText = icoGlyphs[Ico.page]!;
final LucideGlyph glyphFilePen = icoGlyphs[Ico.filePen]!;
final LucideGlyph glyphFilePlus = icoGlyphs[Ico.filePlus]!;
final LucideGlyph glyphListChecks = icoGlyphs[Ico.listChecks]!;
final LucideGlyph glyphEye = icoGlyphs[Ico.eye]!;
final LucideGlyph glyphCircleCheck = icoGlyphs[Ico.circleCheck]!;
final LucideGlyph glyphCircleX = icoGlyphs[Ico.circleX]!;

/// A Lucide glyph at the kit's 1.5 px visual stroke.
Widget glyphIcon(LucideGlyph g, {required double size, required Color color}) =>
    kitIcon(g, size: size, color: color);

/// Mono text style without ligatures (NOTES.md, departure 9).
TextStyle monoStyle(TypeSpec spec, Color color, {Weight? weight}) =>
    ts(spec, color, weight: weight, mono: true).copyWith(
      fontFeatures: const [
        FontFeature.disable('calt'),
        FontFeature.disable('liga'),
      ],
    );

/// Whether the theme asks for touch-sized controls.
bool isTouch(BuildContext context) => context.bb.touch;

/// The last [parts] segments of [path] ("usage/mod.rs").
String tailPath(String path, {int parts = 2}) {
  final list = pathSegments(path);
  if (list.length <= parts) return list.join('/');
  return list.sublist(list.length - parts).join('/');
}

/// "48s", "1m 04s", "1h 02m".
String formatDuration(int ms) {
  final s = (ms / 1000).round();
  if (s < 60) return '${s < 1 ? 1 : s}s';
  final m = s ~/ 60;
  if (m < 60) return '${m}m ${(s % 60).toString().padLeft(2, '0')}s';
  return '${m ~/ 60}h ${(m % 60).toString().padLeft(2, '0')}m';
}

/// "212 B", "2.1 KB", "3.4 MB".
String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// The chevron of a disclosure: down when open, right (rotated down) shut.
class DisclosureChevron extends StatelessWidget {
  const DisclosureChevron({
    super.key,
    required this.open,
    this.size = IconSize.xs,
  });

  final bool open;
  final IconSize size;

  @override
  Widget build(BuildContext context) {
    final t = context.bb;
    return AnimatedRotation(
      turns: open ? 0 : -.25,
      duration: Motion.of(context).fast,
      curve: Motion.ease,
      child: glyphIcon(
        glyphChevronDown,
        size: size.px,
        color: t.colors.iconTertiary,
      ),
    );
  }
}
