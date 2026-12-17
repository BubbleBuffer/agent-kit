// The Lucide glyphs the chrome widgets draw, behind one small widget. The ones
// bb_ui's Ico has are taken from it; the rest (panel-left-close, git-branch,
// ...) are named here. Not exported from the barrel.

import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import '../shared/kit_icon.dart';

final LucideGlyph glyphPanelLeftClose = icoGlyphs[Ico.panelLeftClose]!;
final LucideGlyph glyphPanelLeftOpen = icoGlyphs[Ico.panelLeftOpen]!;
final LucideGlyph glyphSquarePen = icoGlyphs[Ico.compose]!;
final LucideGlyph glyphSearch = icoGlyphs[Ico.search]!;
final LucideGlyph glyphSettings = icoGlyphs[Ico.settings]!;
final LucideGlyph glyphFolderPen = icoGlyphs[Ico.folderPen]!;
final LucideGlyph glyphChevronDown = icoGlyphs[Ico.chevronDown]!;
final LucideGlyph glyphGitBranch = icoGlyphs[Ico.gitBranch]!;
final LucideGlyph glyphLayoutPanelLeft = icoGlyphs[Ico.layoutPanelLeft]!;
final LucideGlyph glyphEllipsis = icoGlyphs[Ico.more]!;
final LucideGlyph glyphMessageSquare = icoGlyphs[Ico.comment]!;
final LucideGlyph glyphMenu = icoGlyphs[Ico.menu]!;
final LucideGlyph glyphBot = icoGlyphs[Ico.bot]!;
final LucideGlyph glyphTerminal = icoGlyphs[Ico.terminal]!;

/// A Lucide [glyph] at [size], drawn at the kit's 1.5 px stroke.
class ChromeIcon extends StatelessWidget {
  const ChromeIcon(
    this.glyph, {
    super.key,
    required this.color,
    this.size = IconSize.sm,
  });

  final LucideGlyph glyph;
  final Color color;
  final IconSize size;

  @override
  Widget build(BuildContext context) =>
      kitIcon(glyph, size: size.px, color: color);
}

final LucideGlyph glyphX = icoGlyphs[Ico.close]!;
