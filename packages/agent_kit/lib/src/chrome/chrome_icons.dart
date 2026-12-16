// The Lucide glyphs the chrome widgets draw, behind one small widget. The ones
// bb_ui's Ico has are taken from it; the rest (panel-left-close, git-branch,
// ...) are named here. Not exported from the barrel.

import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../shared/kit_icon.dart';

const LucideGlyph glyphPanelLeftClose = (
  LucideIcons.panelLeftClose300,
  LucideIcons.panelLeftClose,
  LucideIcons.panelLeftClose500,
);
const LucideGlyph glyphPanelLeftOpen = (
  LucideIcons.panelLeftOpen300,
  LucideIcons.panelLeftOpen,
  LucideIcons.panelLeftOpen500,
);
final LucideGlyph glyphSquarePen = icoGlyphs[Ico.compose]!;
final LucideGlyph glyphSearch = icoGlyphs[Ico.search]!;
final LucideGlyph glyphSettings = icoGlyphs[Ico.settings]!;
const LucideGlyph glyphFolderPen = (
  LucideIcons.folderPen300,
  LucideIcons.folderPen,
  LucideIcons.folderPen500,
);
final LucideGlyph glyphChevronDown = icoGlyphs[Ico.chevronDown]!;
const LucideGlyph glyphGitBranch = (
  LucideIcons.gitBranch300,
  LucideIcons.gitBranch,
  LucideIcons.gitBranch500,
);
const LucideGlyph glyphLayoutPanelLeft = (
  LucideIcons.layoutPanelLeft300,
  LucideIcons.layoutPanelLeft,
  LucideIcons.layoutPanelLeft500,
);
final LucideGlyph glyphEllipsis = icoGlyphs[Ico.more]!;
final LucideGlyph glyphMessageSquare = icoGlyphs[Ico.comment]!;
const LucideGlyph glyphMenu = (
  LucideIcons.menu300,
  LucideIcons.menu,
  LucideIcons.menu500,
);
const LucideGlyph glyphBot = (
  LucideIcons.bot300,
  LucideIcons.bot,
  LucideIcons.bot500,
);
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
