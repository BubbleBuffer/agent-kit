// Small pieces the composer widgets share: Lucide glyphs, the kit's buttons
// (the mockup's .btn, .btn-text and .btn-icon), the key hint, a dashed outline
// and the "waiting 12m" label.
//
// Everything reads BbTheme roles; sizes follow the mockup's app.css. Touch
// sizing follows the form factor (NOTES.md, departure 5): 40 px controls and
// no key hints on a phone-sized window.

import 'dart:async';
import 'dart:math' as math;

import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../shared/kit_icon.dart';
import '../shared/path_segments.dart';
import '../theme/kit_tokens.dart';
import '../theme/theme.dart';

export '../shared/kit_icon.dart' show KitIcon;

/// The Lucide glyphs the composer widgets draw (all three stroke weights): bb_ui's
/// [Ico] glyphs where it has them.
abstract final class ComposerGlyphs {
  static final LucideGlyph square = icoGlyphs[Ico.square]!;
  static final LucideGlyph arrowUp = icoGlyphs[Ico.arrowUp]!;
  static final LucideGlyph arrowDown = icoGlyphs[Ico.arrowDown]!;
  static final LucideGlyph sendHorizontal = icoGlyphs[Ico.sendHorizontal]!;
  static final LucideGlyph chevronDown = icoGlyphs[Ico.chevronDown]!;
  static final LucideGlyph clock = icoGlyphs[Ico.clock]!;
  static final LucideGlyph x = icoGlyphs[Ico.close]!;
  static final LucideGlyph fileText = icoGlyphs[Ico.page]!;
  static final LucideGlyph filePen = icoGlyphs[Ico.filePen]!;
  static final LucideGlyph terminal = icoGlyphs[Ico.terminal]!;
  static final LucideGlyph globe = icoGlyphs[Ico.globe]!;
  static final LucideGlyph search = icoGlyphs[Ico.search]!;
  static final LucideGlyph wrench = icoGlyphs[Ico.wrench]!;
  static final LucideGlyph check = icoGlyphs[Ico.check]!;
  static final LucideGlyph messageSquare = icoGlyphs[Ico.comment]!;
  static final LucideGlyph messageCircleQuestion =
      icoGlyphs[Ico.messageCircleQuestion]!;
}

/// Whether the user points by touch: touch controls, no key hints.
bool isTouch(BbTheme t) => t.touch;

/// The height of the agent's buttons (`--ctl-h`: 32 with a pointer, 48 by
/// touch: bb-ui's mobile control, the smallest comfortable touch target).
double controlHeight(BbTheme t) =>
    isTouch(t) ? ControlSize.xxl.height : t.layout.controlHeight;

/// Gives [child] a touch area at least [minWidth] wide and [minHeight] tall:
/// the child keeps its drawn size and sits in the middle, and a tap in the
/// space around it reaches the child. Neighbours in a row or a wrap stack
/// their areas without overlap, since each one's layout box is the area.
class TouchArea extends SingleChildRenderObjectWidget {
  const TouchArea({
    super.key,
    required this.minHeight,
    this.minWidth = 0,
    super.child,
  });

  final double minHeight;
  final double minWidth;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderTouchArea(minHeight, minWidth);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderTouchArea)
        ..minHeight = minHeight
        ..minWidth = minWidth;
}

class _RenderTouchArea extends RenderShiftedBox {
  _RenderTouchArea(this._minHeight, this._minWidth) : super(null);

  double _minHeight;
  set minHeight(double value) {
    if (value == _minHeight) return;
    _minHeight = value;
    markNeedsLayout();
  }

  double _minWidth;
  set minWidth(double value) {
    if (value == _minWidth) return;
    _minWidth = value;
    markNeedsLayout();
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final size = child?.getDryLayout(constraints.loosen()) ?? Size.zero;
    return constraints.constrain(
      Size(
        size.width < _minWidth ? _minWidth : size.width,
        size.height < _minHeight ? _minHeight : size.height,
      ),
    );
  }

  @override
  void performLayout() {
    final c = child;
    if (c == null) {
      size = constraints.constrain(Size.zero);
      return;
    }
    c.layout(constraints.loosen(), parentUsesSize: true);
    size = constraints.constrain(
      Size(
        c.size.width < _minWidth ? _minWidth : c.size.width,
        c.size.height < _minHeight ? _minHeight : c.size.height,
      ),
    );
    (c.parentData! as BoxParentData).offset = Offset(
      (size.width - c.size.width) / 2,
      (size.height - c.size.height) / 2,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final c = child;
    if (c == null) return false;
    final data = c.parentData! as BoxParentData;
    final left = data.offset.dx, top = data.offset.dy;
    // A tap beside, above or below the child lands on its nearest edge.
    final x = position.dx.clamp(left, left + c.size.width - 0.01);
    final y = position.dy.clamp(top, top + c.size.height - 0.01);
    return result.addWithPaintOffset(
      offset: Offset(left, top),
      position: Offset(x, y),
      hitTest: (result, local) => c.hitTest(result, position: local),
    );
  }
}

/// A shortcut hint: a small outlined mono label (`.kc`).
class KeyCap extends StatelessWidget {
  const KeyCap(this.label, {super.key, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = context.bb;
    return ExcludeSemantics(
      child: Opacity(
        opacity: Alpha.strong,
        child: Container(
          constraints: const BoxConstraints(
            minWidth: KitSizes.keyCap,
            minHeight: KitSizes.keyCap,
          ),
          padding: const EdgeInsets.symmetric(horizontal: Space.xxs),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.sm),
            border: Border.all(color: color.withValues(alpha: Alpha.wash)),
          ),
          child: Text(
            label,
            maxLines: 1,
            style: ts(t.typeScale.caption, color, mono: true),
          ),
        ),
      ),
    );
  }
}

/// How a [KitButton] looks.
enum KitButtonKind {
  /// The solid accent button (Approve, Send).
  primary,

  /// The surface button with a thread outline (For session, Stop).
  secondary,

  /// Text on a hover surface (Review diff, Edit, Back).
  quiet,

  /// A secondary button in the danger ink (Deny in the reason state).
  danger,
}

/// The kit's button. [iconOnly] keeps a square [height] by [height] hit area
/// and the label as the semantics label.
class KitButton extends StatelessWidget {
  const KitButton({
    super.key,
    required this.label,
    required this.onTap,
    this.kind = KitButtonKind.secondary,
    this.icon,
    this.iconSize = IconSize.xs,
    this.keyHint,
    this.iconOnly = false,
    this.height,
    this.type,
    this.hoverBackground,
    this.semanticLabel,
  });

  final String label;

  /// Null disables the button (drawn at 45%).
  final VoidCallback? onTap;
  final KitButtonKind kind;
  final LucideGlyph? icon;
  final IconSize iconSize;

  /// A key hint such as `1`; hidden on touch.
  final String? keyHint;
  final bool iconOnly;

  /// Defaults to the control height, or [ControlSize.sm] ([ControlSize.xl]
  /// on touch) for [quiet].
  final ControlSize? height;

  /// The label's type role; defaults to `ui`.
  final TypeSpec? type;

  /// A tint for hover and focus, for the Send now button.
  final Color? hoverBackground;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.bb;
    final quiet = kind == KitButtonKind.quiet;
    final h =
        height?.height ??
        (quiet
            ? (isTouch(t) ? ControlSize.xl : ControlSize.sm).height
            : controlHeight(t));
    final fg = switch (kind) {
      KitButtonKind.primary => t.onAccent,
      KitButtonKind.danger => t.dangerInk,
      _ => t.ink,
    };
    final style = ts(
      type ?? t.typeScale.ui,
      fg,
      weight: kind == KitButtonKind.primary ? Weight.strong : Weight.strong,
    );
    final hint = keyHint;
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) KitIcon(icon!, size: iconSize, color: fg),
        if (!iconOnly && label.isNotEmpty) ...[
          if (icon != null) const Gap(Space.xs),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        ],
        if (!iconOnly && hint != null && !isTouch(t)) ...[
          const Gap(Space.sm),
          KeyCap(hint, color: fg),
        ],
      ],
    );
    final background = switch (kind) {
      KitButtonKind.primary => t.accent,
      KitButtonKind.quiet => null,
      _ => t.surface,
    };
    final hoverBg =
        hoverBackground ??
        switch (kind) {
          KitButtonKind.primary => t.accentHover,
          KitButtonKind.quiet => t.hover,
          KitButtonKind.danger => Color.alphaBlend(
            t.dangerInk.withValues(alpha: KitAlpha.dangerHover),
            t.surface,
          ),
          KitButtonKind.secondary => Color.alphaBlend(
            t.ink.withValues(alpha: KitAlpha.hover),
            t.surface,
          ),
        };
    final button = Semantics(
      button: true,
      enabled: onTap != null,
      label: semanticLabel ?? label,
      excludeSemantics: true,
      onTap: onTap,
      child: Hover(
        onTap: onTap,
        borderRadius: quiet ? BorderRadius.circular(Radii.md) : Radii.ctl,
        background: background,
        hoverBackground: hoverBg,
        pressedBackground: kind == KitButtonKind.primary
            ? t.accentHover
            : t.pressed,
        border: switch (kind) {
          KitButtonKind.secondary ||
          KitButtonKind.danger => Border.all(color: t.thread),
          _ => null,
        },
        padding: iconOnly
            ? EdgeInsets.zero
            : EdgeInsets.symmetric(horizontal: quiet ? Space.sm : Space.md),
        // A minimum, so the label grows with the text size.
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: h, minWidth: iconOnly ? h : 0),
          child: Center(widthFactor: 1, heightFactor: 1, child: content),
        ),
      ),
    );
    return onTap == null
        ? Opacity(opacity: Alpha.muted, child: button)
        : button;
  }
}

/// A small square icon button (`.btn-icon`).
class KitIconButton extends StatelessWidget {
  const KitIconButton(
    this.glyph, {
    super.key,
    required this.label,
    required this.onTap,
    this.size,
    this.iconSize = IconSize.xs,
  });

  final LucideGlyph glyph;

  /// The semantics label.
  final String label;
  final VoidCallback? onTap;

  /// Defaults to [ControlSize.sm], or [ControlSize.xl] on touch.
  final ControlSize? size;
  final IconSize iconSize;

  @override
  Widget build(BuildContext context) {
    final t = context.bb;
    final s = (size ?? (isTouch(t) ? ControlSize.xl : ControlSize.sm)).height;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Hover(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.md),
        child: SizedBox(
          width: s,
          height: s,
          child: Center(child: KitIcon(glyph, size: iconSize)),
        ),
      ),
    );
  }
}

/// Wraps [child] in an [AppTooltip] when an [Overlay] is available.
class KitTip extends StatelessWidget {
  const KitTip({super.key, required this.message, required this.child});

  final String? message;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final m = message;
    if (m == null || Overlay.maybeOf(context) == null) return child;
    return AppTooltip(label: m, child: child);
  }
}

/// The surface of the approval and question bars: the `ApprovalCard` look
/// (surface, thread outline, panel radius, hairline shadow).
class BarSurface extends StatelessWidget {
  const BarSurface({super.key, required this.padding, required this.child});

  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.bb;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: Radii.panel,
        border: Border.all(color: t.thread),
        boxShadow: t.colors.seam,
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// A dashed rounded outline around [child] (the queued row).
class DashedOutline extends StatelessWidget {
  const DashedOutline({
    super.key,
    required this.color,
    required this.radius,
    required this.child,
  });

  final Color color;
  final BorderRadius radius;
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _DashedPainter(color, radius),
    child: child,
  );
}

class _DashedPainter extends CustomPainter {
  const _DashedPainter(this.color, this.radius);

  final Color color;
  final BorderRadius radius;

  static const _dash = 4.0, _gap = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(radius.toRRect((Offset.zero & size).deflate(.5)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = Stroke.hair;
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(
          metric.extractPath(d, math.min(d + _dash, metric.length)),
          paint,
        );
        d += _dash + _gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedPainter old) =>
      old.color != color || old.radius != radius;
}

/// "waiting 12m": how long a request has waited. Approvals and questions
/// never expire, so this is an age, never a countdown.
String formatWaiting(DateTime requestedAt, DateTime now) {
  final d = now.difference(requestedAt);
  if (d.inMinutes < 1) return 'waiting <1m';
  if (d.inMinutes < 60) return 'waiting ${d.inMinutes}m';
  if (d.inHours < 24) {
    final m = d.inMinutes % 60;
    return m == 0 ? 'waiting ${d.inHours}h' : 'waiting ${d.inHours}h ${m}m';
  }
  return 'waiting ${d.inDays}d';
}

/// The tail of [path] for the action line: `…/usage/mod.rs`. Leading `./` and
/// `../` are dropped; a path of one or two segments is kept whole.
String shortenPath(String path) {
  final segments = [
    for (final s in pathSegments(path))
      if (s != '.' && s != '..') s,
  ];
  if (segments.length <= 2) return segments.join('/');
  return '…/${segments.sublist(segments.length - 2).join('/')}';
}

/// A clock icon with "waiting 12m", refreshed every 30 s. [now] replaces the
/// wall clock (tests, the gallery).
class WaitingLabel extends StatefulWidget {
  const WaitingLabel({super.key, required this.requestedAt, this.now});

  final DateTime requestedAt;
  final DateTime? now;

  @override
  State<WaitingLabel> createState() => _WaitingLabelState();
}

class _WaitingLabelState extends State<WaitingLabel> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(WaitingLabel old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.now == null && _timer == null) {
      _timer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted) setState(() {});
      });
    } else if (widget.now != null) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.bb;
    final now = widget.now ?? DateTime.now();
    final text = formatWaiting(widget.requestedAt, now);
    return KitTip(
      message: 'Requested ${text.substring('waiting '.length)} ago',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          KitIcon(ComposerGlyphs.clock, size: IconSize.xs, color: t.muted),
          const Gap(Space.xxs),
          Text(
            text,
            maxLines: 1,
            softWrap: false,
            style: ts(t.typeScale.uiSmall, t.muted),
          ),
        ],
      ),
    );
  }
}
