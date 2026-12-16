// The chat header (`.hdr` in the mockup's app.css): a neutral session tile,
// the title, the status pill, the branch, the context meter, the workspace
// layout toggle and the session menu. Narrow widths drop the tile, the branch
// and the meter's label together, as the mockup does when compact; the title
// and branch truncate before that.

import 'dart:math' as math;

import 'package:agent_kit_core/agent_kit_core.dart'
    show ChatStatus, ChatSummary, Usage;
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import '../status/status.dart';
import '../theme/kit_tokens.dart';
import '../theme/theme.dart';
import 'chrome_button.dart';
import 'chrome_format.dart';
import 'chrome_icons.dart';
import 'rail_layout.dart';

/// One entry of the session menu.
@immutable
class ChromeMenuItem {
  const ChromeMenuItem(
    this.label,
    this.onTap, {
    this.glyph,
    this.danger = false,
    this.separatorBefore = false,
  });

  final String label;
  final VoidCallback onTap;
  final LucideGlyph? glyph;
  final bool danger;
  final bool separatorBefore;
}

/// The chat header. [chat] gives the title and the status; [branch] and
/// [worktree] (the branch's tooltip) come from the snapshot's workspace and
/// [usage] feeds the context meter.
///
/// [onToggleWorkspace] adds the layout toggle (pressed while
/// [workspaceShown]); [menuItems] fill the session menu. Inside a
/// `RailLayout` the header also shows a `RailShowButton` at its left.
class ChatHeader extends StatelessWidget {
  const ChatHeader({
    super.key,
    required this.chat,
    this.branch,
    this.worktree,
    this.usage,
    this.statusDetail,
    this.workspaceShown = false,
    this.onToggleWorkspace,
    this.menuItems = const [],
    this.hideEmptyMenu = false,
    this.onOpenContext,
  });

  final ChatSummary chat;
  final String? branch;
  final String? worktree;
  final Usage? usage;

  /// Text after the pill's label ("Running · 3 agents").
  final String? statusDetail;
  final bool workspaceShown;
  final VoidCallback? onToggleWorkspace;
  final List<ChromeMenuItem> menuItems;

  /// Leaves the ⋯ button out when there are no [menuItems], instead of
  /// drawing it disabled.
  final bool hideEmptyMenu;

  /// Makes the context meter a button that opens the Context pane. Without
  /// it the meter is a plain readout.
  final VoidCallback? onOpenContext;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    final button = theme.metrics.control;
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow =
            constraints.hasBoundedWidth &&
            constraints.maxWidth < SizeClass.mediumWidth;
        final gap = narrow ? Space.xs : Space.sm;
        final fraction = usage?.contextFraction;
        Widget meter(bool label) => ContextMeter(
          fraction: fraction!,
          contextTokens: usage?.contextTokens,
          contextLimit: usage?.contextLimit,
          showLabel: label,
          onTap: onOpenContext,
        );
        return DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: theme.colors.borderSubtle),
            ),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: narrow ? KitSizes.compactHeader : Layout.topbarHeight,
            ),
            child: Padding(
              padding: narrow
                  ? const EdgeInsets.symmetric(horizontal: Space.sm)
                  : const EdgeInsets.fromLTRB(Space.lg, 0, Space.md, 0),
              child: Row(
                children: [
                  RailShowButton(gap: gap, size: button),
                  Expanded(
                    child: narrow
                        ? _NarrowTitle(
                            chat: chat,
                            statusDetail: statusDetail,
                            gap: gap,
                            meter: fraction == null ? null : meter(false),
                          )
                        : LayoutBuilder(
                            builder: (context, title) => Row(
                              children: [
                                const _Tile(),
                                Gap(gap),
                                Flexible(
                                  child: Text(
                                    chat.title,
                                    style: ts(
                                      theme.typeScale.ui,
                                      theme.ink,
                                      weight: Weight.strong,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Gap(gap),
                                // The pill gives way (ellipsis) only when the
                                // title has no room left at all.
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth:
                                        title.maxWidth *
                                        KitSizes.headerPillShare,
                                  ),
                                  child: StatusMark.pill(
                                    chat.status,
                                    detail: statusDetail,
                                  ),
                                ),
                                if (branch != null) ...[
                                  Gap(gap),
                                  Flexible(
                                    child: _Branch(
                                      branch: branch!,
                                      worktree: worktree,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                  ),
                  if (!narrow && fraction != null) meter(true),
                  if (onToggleWorkspace != null)
                    ChromeIconButton(
                      glyphLayoutPanelLeft,
                      key: const ValueKey('header-workspace'),
                      label: 'Workspace',
                      size: button,
                      selected: workspaceShown,
                      toggled: workspaceShown,
                      onTap: onToggleWorkspace,
                    ),
                  if (!hideEmptyMenu || menuItems.isNotEmpty)
                    Builder(
                      builder: (buttonContext) => ChromeIconButton(
                        glyphEllipsis,
                        key: const ValueKey('header-menu'),
                        label: 'Session menu',
                        size: button,
                        glyphSize: IconSize.lg,
                        onTap: menuItems.isEmpty
                            ? null
                            : () => _openMenu(buttonContext),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _openMenu(BuildContext buttonContext) async {
    // Each row picks its index; the popover completes with it and the item's
    // callback runs once the menu is closed.
    final picked = await showPopover<int>(
      buttonContext,
      globalRectOf(buttonContext),
      (menuContext) => MenuList(
        width: Widths.popover,
        children: [
          for (final (i, item) in menuItems.indexed) ...[
            if (item.separatorBefore) const MenuSeparator(),
            MenuItem(
              label: item.label,
              danger: item.danger,
              leading: item.glyph == null
                  ? null
                  : ChromeIcon(
                      item.glyph!,
                      size: IconSize.md,
                      color: item.danger
                          ? menuContext.colors.inlineCodeText
                          : menuContext.colors.iconPrimary,
                    ),
              intent: PickIntent<int>(i),
            ),
          ],
        ],
      ),
    );
    if (picked != null) menuItems[picked].onTap();
  }
}

/// The neutral session icon: surface, seam border, ink glyph.
class _Tile extends StatelessWidget {
  const _Tile();

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: KitSizes.sessionTile,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.surface,
            borderRadius: BorderRadius.circular(Radii.md),
            border: Border.all(color: theme.seam),
          ),
          child: Center(
            child: ChromeIcon(
              glyphMessageSquare,
              size: IconSize.xs,
              color: theme.ink,
            ),
          ),
        ),
      ),
    );
  }
}

class _Branch extends StatelessWidget {
  const _Branch({required this.branch, this.worktree});

  final String branch;
  final String? worktree;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    return chromeTooltip(
      context,
      worktree ?? branch,
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ChromeIcon(glyphGitBranch, size: IconSize.xs, color: theme.muted),
          const Gap(Space.xxs),
          Flexible(
            child: Text(
              branch,
              style: ts(theme.typeScale.codeSmall, theme.muted, mono: true),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// The context meter: "38% context" and a thin bar. [showLabel] false leaves
/// the bar alone (narrow headers). The tooltip says "Context: 38% of 128k"
/// when the token figures are known.
class ContextMeter extends StatelessWidget {
  const ContextMeter({
    super.key,
    required this.fraction,
    this.contextTokens,
    this.contextLimit,
    this.showLabel = true,
    this.onTap,
  });

  /// The fill, 0 to 1 (`Usage.contextFraction`).
  final double fraction;
  final int? contextTokens;
  final int? contextLimit;
  final bool showLabel;

  /// Turns the meter into a button ("38% context"); the tap opens the
  /// Context pane.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    final percent = (fraction * 100).round();
    final tip = contextLimit == null
        ? 'Context: $percent%'
        : 'Context: $percent% of ${formatTokens(contextLimit!)}';
    final readout = Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.xs),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showLabel) ...[
            Text(
              '$percent% context',
              style: ts(theme.typeScale.uiSmall, theme.faint),
              maxLines: 1,
            ),
            const Gap(Space.sm),
          ],
          Container(
            width: KitSizes.headerMeter,
            height: Stroke.bold,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: theme.seam,
              borderRadius: BorderRadius.circular(Radii.sm),
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: fraction.clamp(0.0, 1.0),
                child: ColoredBox(color: theme.threadStrong),
              ),
            ),
          ),
        ],
      ),
    );
    final tap = onTap;
    if (tap == null) {
      return chromeTooltip(
        context,
        tip,
        Semantics(
          label: '$percent% context used',
          excludeSemantics: true,
          child: readout,
        ),
      );
    }
    return chromeTooltip(
      context,
      tip,
      Semantics(
        button: true,
        label: '$percent% context used. Open the context view',
        excludeSemantics: true,
        onTap: tap,
        child: Hover(
          key: const ValueKey('header-context'),
          onTap: tap,
          borderRadius: Radii.ctl,
          hoverBackground: theme.hover,
          pressedBackground: theme.pressed,
          lift: 0,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: theme.metrics.control.height,
            ),
            child: Center(heightFactor: 1, child: readout),
          ),
        ),
      ),
    );
  }
}

/// The title, status and context bar of a narrow header, in this order of
/// give: the bar goes first (when the title and the whole status fit without
/// it, both show whole); then the title ellipsizes, while "Waiting for you"
/// and "Failed" keep their label and the other states shrink to their mark
/// (the square, the check, the ring), never to a bare dot. The tooltip and
/// the semantics keep the whole status.
class _NarrowTitle extends StatelessWidget {
  const _NarrowTitle({
    required this.chat,
    required this.statusDetail,
    required this.gap,
    required this.meter,
  });

  final ChatSummary chat;
  final String? statusDetail;
  final double gap;

  /// The context bar, or null when the chat has no usage yet.
  final Widget? meter;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    final scaler = MediaQuery.textScalerOf(context);
    final titleStyle = ts(theme.typeScale.ui, theme.ink, weight: Weight.strong);
    final pillStyle = ts(
      theme.typeScale.uiSmall,
      theme.ink,
      weight: Weight.strong,
    );
    double textWidth(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      return painter.width;
    }

    final keepsLabel =
        chat.status == ChatStatus.needsYou || chat.status == ChatStatus.failed;
    final label = statusLabel(chat.status);
    final whole = statusDetail == null ? label : '$label · $statusDetail';
    // What a pill takes besides its text: the "needs you" pill its padding and
    // hairline, the others their icon and its gap (measured high).
    double pillWidth(String text) =>
        textWidth(text, pillStyle) +
        (chat.status == ChatStatus.needsYou
            ? 2 * Space.sm + 2
            : IconSize.xs.px + Space.xxs) +
        8;
    final title = Text(
      chat.title,
      style: titleStyle,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    final meterWidth = meter == null
        ? 0.0
        : 2 * Space.xs + KitSizes.headerMeter;

    return LayoutBuilder(
      builder: (context, box) {
        final need = textWidth(chat.title, titleStyle) + gap + pillWidth(whole);
        final room = box.maxWidth;
        Widget row(Widget status, {bool bar = false}) => Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(child: title),
                  Gap(gap),
                  // The status is cut only when nothing is left of the title.
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: room.isFinite ? math.max(0, room - gap) : room,
                    ),
                    child: status,
                  ),
                ],
              ),
            ),
            if (bar) meter!,
          ],
        );
        if (!room.isFinite || need <= room - meterWidth) {
          return row(
            StatusMark.pill(chat.status, detail: statusDetail),
            bar: meter != null && room.isFinite,
          );
        }
        if (need <= room) {
          return row(StatusMark.pill(chat.status, detail: statusDetail));
        }
        if (keepsLabel) {
          return row(_described(context, whole, StatusMark.pill(chat.status)));
        }
        return row(
          _described(context, whole, StatusMark.pill(chat.status, label: '')),
        );
      },
    );
  }

  Widget _described(BuildContext context, String text, Widget child) =>
      chromeTooltip(
        context,
        text,
        Semantics(label: text, excludeSemantics: true, child: child),
      );
}
