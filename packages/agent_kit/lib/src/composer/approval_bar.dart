// ApprovalBar: the request the agent is waiting on, above the composer.
//
// Line one is the "Needs approval" pill (a StatusMark) and how long the
// request has waited ("waiting 12m", from `requestedAt`: approvals never
// expire, so there is no countdown). Line two is the tool, the path, the
// +/- counts and Review diff. The actions are Approve (primary), For session
// and Deny, with the keys 1, 2 and 3.
//
// Keys 1/2/3 (SPEC.md, section 10) fire the actions while focus is not in a
// text field, or while focus is inside the bar (outside its reason field),
// or while the composer is empty ([ApprovalBar.composerEmpty]).
//
// Deny opens an optional reason field in the bar: Enter denies, Esc goes back.
// Layout: two lines on the left and the actions on the right when the bar is
// wide, the actions under the request when it is narrower, and three equal
// buttons across a compact (< 600 px) bar. Key hints hide on touch.

import 'dart:convert' show JsonEncoder, jsonDecode;

import 'package:agent_kit_core/agent_kit_core.dart'
    show Approval, ApprovalDecision, ChatStatus, FileDiff, ToolKind;
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../status/status.dart';
import '../theme/kit_tokens.dart';
import '../theme/theme.dart';
import 'composer_parts.dart';

/// The approval bar for one pending [approval].
class ApprovalBar extends StatefulWidget {
  /// Creates the bar.
  const ApprovalBar({
    super.key,
    required this.approval,
    required this.onDecide,
    this.onReview,
    this.now,
    this.composerEmpty,
    this.initiallyDenying = false,
    this.captureKeys = true,
    this.enabled = true,
    this.allowNote = true,
    this.position,
    this.total,
  });

  /// Which of [total] waiting requests this is (1-based); "1 of 3" shows
  /// beside the pill when there are several.
  final int? position, total;

  /// The request (its tool, target, diff and `requestedAt`).
  final Approval approval;

  /// The decision, for `decideApproval`. A denial may carry a reason.
  final ValueChanged<ApprovalDecision> onDecide;

  /// Review diff was pressed. The link shows only when there is a handler
  /// and the approval has a diff.
  final VoidCallback? onReview;

  /// Replaces the wall clock for "waiting 12m" (tests, the gallery).
  final DateTime? now;

  /// Whether the composer is empty. Pressing 1, 2 or 3 in a focused, empty
  /// composer acts on the approval. Without it, only keys outside text fields
  /// and inside the bar do.
  final bool Function()? composerEmpty;

  /// Starts in the reason state (the gallery's specimen of it).
  final bool initiallyDenying;

  /// Whether the bar listens for 1, 2 and 3. Turn it off on all but one bar
  /// when several are shown at once (the gallery).
  final bool captureKeys;

  /// Whether the bar can decide. Off, the request is still shown, but Approve,
  /// For session and Deny are drawn disabled, do nothing when pressed, and
  /// 1, 2 and 3 are not captured (a read-only host). [onDecide] is never
  /// called then. Review diff stays available: reading changes nothing.
  final bool enabled;

  /// Whether the card offers "Add note", a note sent with an approval. A host
  /// whose backend does not carry a note on approve turns it off, so no control
  /// takes text it would drop. Default on.
  final bool allowNote;

  @override
  State<ApprovalBar> createState() => _ApprovalBarState();
}

class _ApprovalBarState extends State<ApprovalBar> {
  final _barFocus = FocusNode(
    debugLabel: 'approval bar',
    canRequestFocus: false,
    skipTraversal: true,
  );
  final _denyAnchor = FocusNode(
    debugLabel: 'approval deny',
    skipTraversal: true,
  );
  final _reason = TextEditingController();
  final _reasonFocus = FocusNode(debugLabel: 'approval reason');
  late bool _denying = widget.initiallyDenying;
  final _note = TextEditingController();
  final _noteFocus = FocusNode(debugLabel: 'approval note');
  bool _noting = false;

  @override
  void initState() {
    super.initState();
    _bars.add(this);
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    _bars.remove(this);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _barFocus.dispose();
    _denyAnchor.dispose();
    _reason.dispose();
    _reasonFocus.dispose();
    _note.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  bool _isEditing(FocusNode? node) {
    final context = node?.context;
    if (context == null) return false;
    return context.widget is EditableText ||
        context.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  FocusNode? _pane;

  bool get _live =>
      mounted &&
      widget.enabled &&
      widget.captureKeys &&
      !_denying &&
      widget.approval.isPending;

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent || !_live || !_elected(this)) return false;
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed ||
        keys.isMetaPressed ||
        keys.isAltPressed ||
        keys.isShiftPressed) {
      return false;
    }
    final key = event.logicalKey;
    final VoidCallback? action;
    if (key == LogicalKeyboardKey.digit1 || key == LogicalKeyboardKey.numpad1) {
      action = _approve;
    } else if (key == LogicalKeyboardKey.digit2 ||
        key == LogicalKeyboardKey.numpad2) {
      action = _forSession;
    } else if (key == LogicalKeyboardKey.digit3 ||
        key == LogicalKeyboardKey.numpad3) {
      action = _openDeny;
    } else {
      action = null;
    }
    if (action == null) return false;
    final focus = FocusManager.instance.primaryFocus;
    if (_isEditing(focus)) {
      if (_barFocus.hasFocus) return false; // typing in the bar
      if (widget.composerEmpty?.call() != true) return false;
    }
    action();
    return true;
  }

  void _decide(ApprovalDecision decision) {
    if (widget.enabled) widget.onDecide(decision);
  }

  void _approve() {
    final note = _note.text.trim();
    _decide(
      note.isEmpty
          ? ApprovalDecision.approve
          : ApprovalDecision.approveWithNote(note),
    );
  }

  void _forSession() {
    final note = _note.text.trim();
    _decide(
      note.isEmpty
          ? ApprovalDecision.approveForSession
          : ApprovalDecision.approveForSessionWithNote(note),
    );
  }

  void _toggleNote() {
    setState(() => _noting = !_noting);
    if (_noting) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _noteFocus.requestFocus();
      });
    } else {
      _note.clear();
    }
  }

  void _openDeny() {
    if (!widget.enabled) return;
    setState(() => _denying = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _reasonFocus.requestFocus();
    });
  }

  void _back() {
    setState(() {
      _denying = false;
      _reason.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _denyAnchor.requestFocus();
      _denyAnchor.nextFocus();
    });
  }

  void _deny() {
    final reason = _reason.text.trim();
    _decide(
      reason.isEmpty
          ? const ApprovalDecision.deny()
          : ApprovalDecision.deny(reason),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _pane = ApprovalKeyPane.maybeOf(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.bb;
    final touch = isTouch(t);
    return Focus(
      focusNode: _barFocus,
      child: Semantics(
        container: true,
        label: _denying ? 'Deny request' : 'Approval needed',
        child: AdaptiveLayout(
          builder: (context, size) => LayoutBuilder(
            builder: (context, box) {
              // Too little height for a fixed footer: the card scrolls as one
              // and takes less padding.
              final whole = size.isCompact && box.maxHeight < _wholeScroll;
              final v = touch ? Space.md : Space.sm;
              return BarSurface(
                padding: EdgeInsets.fromLTRB(
                  Space.md,
                  whole ? Space.sm : v,
                  touch ? Space.md : Space.sm,
                  whole ? Space.xs : v,
                ),
                child: _denying
                    ? _denyBody(context, t, size, whole)
                    : _body(context, t, size, whole),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, BbTheme t, SizeClass size, bool whole) {
    final h = controlHeight(t);
    final what = _What(
      approval: widget.approval,
      now: widget.now,
      onReview: widget.onReview,
      position: widget.position,
      total: widget.total,
      noting: _noting,
      onNote: widget.enabled && widget.allowNote ? _toggleNote : null,
      noteField: _noting
          ? FieldFrame(
              height: h,
              padding: const EdgeInsets.symmetric(horizontal: Space.md),
              child: Semantics(
                label: 'Note for the agent',
                textField: true,
                child: PlainField(
                  controller: _note,
                  focusNode: _noteFocus,
                  style: ts(
                    isTouch(t) ? t.typeScale.body : t.typeScale.ui,
                    t.ink,
                    weight: Weight.regular,
                  ),
                  placeholder: 'Note for the agent (optional)',
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _approve(),
                ),
              ),
            )
          : null,
    );
    final actions = <Widget>[
      KitButton(
        label: 'Approve',
        kind: KitButtonKind.primary,
        keyHint: size.isCompact ? null : '1',
        onTap: widget.enabled ? _approve : null,
      ),
      KitButton(
        label: 'For session',
        keyHint: size.isCompact ? null : '2',
        onTap: widget.enabled ? _forSession : null,
      ),
      Focus(
        focusNode: _denyAnchor,
        child: KitButton(
          label: 'Deny',
          keyHint: size.isCompact ? null : '3',
          onTap: widget.enabled ? _openDeny : null,
        ),
      ),
    ];
    if (size.isCompact) {
      // Every label shows whole: equal thirds when they fit, else each at its
      // own width, wrapping when a row is full.
      final foot = _ActionRow(spacing: Space.sm, children: actions);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // A short pane scrolls the request; the actions stay in reach.
          Flexible(
            child: _Scroll(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  what,
                  if (whole) ...[const Gap(Space.sm), foot],
                ],
              ),
            ),
          ),
          if (!whole) ...[const Gap(Space.sm), foot],
        ],
      );
    }
    final acts = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: Space.sm,
      children: actions,
    );
    return _Scroll(
      child: _WrapActs(what: what, acts: acts),
    );
  }

  Widget _denyBody(
    BuildContext context,
    BbTheme t,
    SizeClass size,
    bool whole,
  ) {
    final a = widget.approval;
    final subject = a.target ?? a.diff?.path;
    final h = controlHeight(t);
    final field = FieldFrame(
      height: h,
      padding: const EdgeInsets.symmetric(horizontal: Space.md),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape) {
            _back();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Semantics(
          label: 'Reason for the agent',
          textField: true,
          child: PlainField(
            controller: _reason,
            focusNode: _reasonFocus,
            style: ts(
              isTouch(t) ? t.typeScale.body : t.typeScale.ui,
              t.ink,
              weight: Weight.regular,
            ),
            placeholder: 'Reason for the agent (optional)',
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _deny(),
          ),
        ),
      ),
    );
    final buttons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        KitButton(
          label: 'Back',
          kind: KitButtonKind.quiet,
          height: isTouch(t) ? ControlSize.xxl : null,
          onTap: _back,
        ),
        const Gap(Space.sm),
        KitButton(
          label: 'Deny',
          kind: KitButtonKind.danger,
          onTap: widget.enabled ? _deny : null,
        ),
      ],
    );
    final title = Row(
      children: [
        Text(
          'Deny ${a.tool}',
          maxLines: 1,
          style: ts(t.typeScale.ui, t.ink, weight: Weight.strong),
        ),
        if (subject != null) ...[
          const Gap(Space.sm),
          Flexible(
            child: Text(
              size.isCompact ? shortenPath(subject) : subject,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: ts(t.typeScale.code, t.muted, mono: true),
            ),
          ),
        ],
      ],
    );
    if (size.isCompact) {
      final foot = Align(alignment: Alignment.centerRight, child: buttons);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The field scrolls into view while typing; the buttons stay put
          // unless there is no room for them.
          Flexible(
            child: _Scroll(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  title,
                  const Gap(Space.sm),
                  field,
                  if (whole) ...[const Gap(Space.sm), foot],
                ],
              ),
            ),
          ),
          if (!whole) ...[const Gap(Space.sm), foot],
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title,
        const Gap(Space.sm),
        Row(
          children: [
            Expanded(child: field),
            const Gap(Space.sm),
            buttons,
          ],
        ),
      ],
    );
  }
}

/// Below this height the whole bar scrolls, its actions with it.
const _wholeScroll = 240.0;

/// Scrolls [child] when the bar is given less height than it needs. At its
/// natural height it lays out exactly as [child] would.
class _Scroll extends StatelessWidget {
  const _Scroll({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      SingleChildScrollView(primary: false, child: child);
}

/// The two lines on the left: pill and age, then the action.
class _What extends StatefulWidget {
  const _What({
    required this.approval,
    this.now,
    this.onReview,
    this.position,
    this.total,
    this.noting = false,
    this.onNote,
    this.noteField,
  });

  final Approval approval;
  final DateTime? now;
  final VoidCallback? onReview;
  final int? position, total;
  final bool noting;
  final VoidCallback? onNote;
  final Widget? noteField;

  @override
  State<_What> createState() => _WhatState();
}

class _WhatState extends State<_What> {
  bool _details = false;

  Approval get approval => widget.approval;
  VoidCallback? get onReview => widget.onReview;
  DateTime? get now => widget.now;
  int? get position => widget.position;
  int? get total => widget.total;
  bool get noting => widget.noting;
  VoidCallback? get onNote => widget.onNote;
  Widget? get noteField => widget.noteField;

  static LucideGlyph _glyph(ToolKind kind) => switch (kind) {
    ToolKind.edit || ToolKind.write => ComposerGlyphs.filePen,
    ToolKind.exec => ComposerGlyphs.terminal,
    ToolKind.web => ComposerGlyphs.globe,
    ToolKind.search => ComposerGlyphs.search,
    ToolKind.read => ComposerGlyphs.fileText,
    ToolKind.other => ComposerGlyphs.wrench,
  };

  @override
  Widget build(BuildContext context) {
    final t = context.bb;
    final diff = approval.diff;
    final subject = approval.target ?? diff?.path ?? approval.summary;
    final args = _prettyArguments(approval.arguments);
    final isPath =
        approval.kind == ToolKind.edit ||
        approval.kind == ToolKind.write ||
        approval.kind == ToolKind.read;
    final mono = t.typeScale.code;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.xxs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const StatusMark.pill(ChatStatus.needsYou, label: 'Needs approval'),
            WaitingLabel(requestedAt: approval.requestedAt, now: now),
            if (position != null && total != null && total! > 1)
              Text(
                '$position of $total',
                maxLines: 1,
                style: ts(t.typeScale.uiSmall, t.muted),
              ),
          ],
        ),
        const Gap(Space.xxs),
        // The request, then its counts and buttons; they wrap under it when
        // the line is full.
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: Space.xxs,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Gap(Space.hair),
                KitIcon(_glyph(approval.kind), size: IconSize.xs),
                const Gap(Space.xs),
                Text(
                  approval.tool,
                  maxLines: 1,
                  style: ts(
                    t.typeScale.code,
                    t.ink,
                    mono: true,
                    weight: Weight.strong,
                  ),
                ),
                if (subject != null) ...[
                  const Gap(Space.xs),
                  Flexible(
                    child: KitTip(
                      message: subject,
                      child: Text(
                        isPath ? shortenPath(subject) : subject,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: ts(mono, t.muted, mono: true),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (diff != null) ..._counts(t, diff),
                if (diff != null && onReview != null) ...[
                  const Gap(Space.hair),
                  KitButton(
                    label: 'Review diff',
                    kind: KitButtonKind.quiet,
                    height: isTouch(t) ? ControlSize.xxl : null,
                    onTap: onReview,
                  ),
                ],
                if (onNote != null) ...[
                  const Gap(Space.hair),
                  KitButton(
                    label: noting ? 'Remove note' : 'Add note',
                    kind: KitButtonKind.quiet,
                    height: isTouch(t) ? ControlSize.xxl : null,
                    onTap: onNote,
                  ),
                ],
                if (args != null) ...[
                  const Gap(Space.hair),
                  KitButton(
                    label: _details ? 'Hide details' : 'Details',
                    kind: KitButtonKind.quiet,
                    height: isTouch(t) ? ControlSize.xxl : null,
                    onTap: () => setState(() => _details = !_details),
                  ),
                ],
              ],
            ),
          ],
        ),
        if (noteField != null) ...[const Gap(Space.xs), noteField!],
        if (args != null && _details) ...[
          const Gap(Space.xs),
          Semantics(
            label: 'Request arguments',
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(Space.sm),
              decoration: BoxDecoration(
                borderRadius: Radii.field,
                border: Border.all(color: t.colors.borderSubtle),
              ),
              child: Text(
                args,
                style: ts(t.typeScale.codeSmall, t.ink, mono: true),
              ),
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _counts(BbTheme t, FileDiff diff) {
    final style = ts(
      t.typeScale.codeSmall,
      t.ink,
      mono: true,
      weight: Weight.strong,
    );
    return [
      const Gap(Space.xs),
      Text(
        '+${diff.added}',
        maxLines: 1,
        style: style.copyWith(color: t.constructiveInk),
      ),
      const Gap(Space.xs),
      Text(
        '−${diff.removed}',
        maxLines: 1,
        style: style.copyWith(color: t.dangerInk),
      ),
    ];
  }
}

/// The request and its actions, laid out like the mockup's flex row with wrap
/// (`.ap-what{flex:1 1 280px}`, `.ap-acts{flex:1 0 auto; justify-content:
/// flex-end}`): side by side while the request keeps at least 280 px, else the
/// actions drop under it, right-aligned. It follows the width it is given, not
/// a fixed breakpoint.
class _WrapActs extends MultiChildRenderObjectWidget {
  _WrapActs({required Widget what, required Widget acts})
    : super(children: [what, acts]);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderWrapActs();
}

typedef _Plan = ({Size size, Offset what, Offset acts});

class _RenderWrapActs extends RenderBox
    with
        ContainerRenderObjectMixin<
          RenderBox,
          ContainerBoxParentData<RenderBox>
        >,
        RenderBoxContainerDefaultsMixin<
          RenderBox,
          ContainerBoxParentData<RenderBox>
        > {
  static const _minWhat = KitSizes.approvalRequestMin;
  static const _gapX = Space.md;
  static const _gapY = Space.sm;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ActsParentData) {
      child.parentData = _ActsParentData();
    }
  }

  RenderBox get _what => firstChild!;
  RenderBox get _acts => childAfter(firstChild!)!;

  _Plan _plan(BoxConstraints c, ChildLayouter layout) {
    final maxW = c.hasBoundedWidth ? c.maxWidth : double.infinity;
    final a = layout(_acts, BoxConstraints(maxWidth: maxW));
    if (maxW.isFinite && maxW < _minWhat + _gapX + a.width) {
      final w = layout(_what, BoxConstraints(minWidth: maxW, maxWidth: maxW));
      return (
        size: c.constrain(Size(maxW, w.height + _gapY + a.height)),
        what: Offset.zero,
        acts: Offset(maxW - a.width, w.height + _gapY),
      );
    }
    final whatW = maxW.isFinite ? maxW - _gapX - a.width : null;
    final w = layout(
      _what,
      whatW == null
          ? const BoxConstraints()
          : BoxConstraints(minWidth: whatW, maxWidth: whatW),
    );
    final h = w.height > a.height ? w.height : a.height;
    final width = maxW.isFinite ? maxW : w.width + _gapX + a.width;
    return (
      size: c.constrain(Size(width, h)),
      what: Offset(0, (h - w.height) / 2),
      acts: Offset(width - a.width, (h - a.height) / 2),
    );
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _plan(constraints, ChildLayoutHelper.dryLayoutChild).size;

  @override
  void performLayout() {
    final plan = _plan(constraints, ChildLayoutHelper.layoutChild);
    (_what.parentData! as _ActsParentData).offset = plan.what;
    (_acts.parentData! as _ActsParentData).offset = plan.acts;
    size = plan.size;
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    final a = _acts.getMinIntrinsicWidth(height);
    final w = _what.getMinIntrinsicWidth(height);
    return a > w ? a : w;
  }

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _what.getMaxIntrinsicWidth(height) +
      _gapX +
      _acts.getMaxIntrinsicWidth(height);

  @override
  double computeMinIntrinsicHeight(double width) =>
      getDryLayout(BoxConstraints(maxWidth: width)).height;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      getDryLayout(BoxConstraints(maxWidth: width)).height;

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

class _ActsParentData extends ContainerBoxParentData<RenderBox> {}

/// The compact bar's buttons: three equal thirds of the row when every label
/// fits in one, else each button at its own width spread to fill its row, and
/// a row that is full wraps to the next line. No label is ever cut.
class _ActionRow extends MultiChildRenderObjectWidget {
  const _ActionRow({required this.spacing, required super.children});

  final double spacing;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderActionRow(spacing);

  @override
  void updateRenderObject(BuildContext context, _RenderActionRow renderObject) {
    renderObject.spacing = spacing;
  }
}

typedef _RowPlan = ({Size size, List<Rect> slots});

class _RenderActionRow extends RenderBox
    with
        ContainerRenderObjectMixin<
          RenderBox,
          ContainerBoxParentData<RenderBox>
        >,
        RenderBoxContainerDefaultsMixin<
          RenderBox,
          ContainerBoxParentData<RenderBox>
        > {
  _RenderActionRow(this._spacing);

  double _spacing;
  set spacing(double value) {
    if (value == _spacing) return;
    _spacing = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! ContainerBoxParentData<RenderBox>) {
      child.parentData = _ActsParentData();
    }
  }

  List<RenderBox> get _kids => [
    for (var c = firstChild; c != null; c = childAfter(c)) c,
  ];

  _RowPlan _plan(BoxConstraints c, ChildLayouter layout) {
    final kids = _kids;
    if (kids.isEmpty) return (size: c.constrain(Size.zero), slots: const []);
    final natural = [
      for (final k in kids)
        layout(k, BoxConstraints(maxWidth: c.maxWidth)).width,
    ];
    final s = _spacing;
    final width = c.hasBoundedWidth
        ? c.maxWidth
        : natural.fold<double>(0, (a, b) => a + b) + s * (kids.length - 1);
    final widest = natural.fold<double>(0, (a, b) => a > b ? a : b);
    // Rows of indexes and the width of each button.
    final rows = <List<int>>[];
    final widths = List<double>.filled(kids.length, 0);
    if (kids.length * widest + (kids.length - 1) * s <= width) {
      rows.add([for (var i = 0; i < kids.length; i++) i]);
      for (var i = 0; i < kids.length; i++) {
        widths[i] = (width - (kids.length - 1) * s) / kids.length;
      }
    } else {
      var used = 0.0;
      for (var i = 0; i < kids.length; i++) {
        if (rows.isEmpty || used + s + natural[i] > width) {
          rows.add([]);
          used = natural[i];
        } else {
          used += s + natural[i];
        }
        rows.last.add(i);
      }
      for (final row in rows) {
        final sum = row.fold<double>(0, (a, i) => a + natural[i]);
        final extra = (width - sum - (row.length - 1) * s) / row.length;
        for (final i in row) {
          widths[i] = natural[i] + extra;
        }
      }
    }
    final slots = List<Rect>.filled(kids.length, Rect.zero);
    var y = 0.0;
    for (final row in rows) {
      var x = 0.0;
      final heights = [
        for (final i in row)
          layout(kids[i], BoxConstraints.tightFor(width: widths[i])).height,
      ];
      final rowH = heights.fold<double>(0, (a, b) => a > b ? a : b);
      for (final (n, i) in row.indexed) {
        slots[i] = Rect.fromLTWH(
          x,
          y + (rowH - heights[n]) / 2,
          widths[i],
          heights[n],
        );
        x += widths[i] + s;
      }
      y += rowH + s;
    }
    return (size: c.constrain(Size(width, y - s)), slots: slots);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _plan(constraints, ChildLayoutHelper.dryLayoutChild).size;

  @override
  void performLayout() {
    final plan = _plan(constraints, ChildLayoutHelper.layoutChild);
    for (final (i, k) in _kids.indexed) {
      (k.parentData! as ContainerBoxParentData<RenderBox>).offset =
          plan.slots[i].topLeft;
    }
    size = plan.size;
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      getDryLayout(BoxConstraints(maxWidth: width)).height;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      getDryLayout(BoxConstraints(maxWidth: width)).height;

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// The arguments for the details view: JSON indented, anything else as it is;
/// null when the request carries none.
String? _prettyArguments(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  try {
    return const JsonEncoder.withIndent('  ').convert(jsonDecode(raw));
  } on FormatException {
    return raw;
  }
}

// Which bar answers 1, 2 and 3 when several are on screen (two chat panes
// side by side): the bar whose pane has focus, else the bar whose pane had it
// last, else the first. Never more than one. A bar outside any
// [ApprovalKeyPane] has no pane and only wins by being first.
final _bars = <_ApprovalBarState>[];
FocusNode? _recentPane;

bool _elected(_ApprovalBarState bar) {
  if (_bars.length < 2) return true;
  // A focused pane owns the keys even when its own bar cannot take them
  // (typing a reason): another pane's bar must not answer then.
  for (final b in _bars) {
    if (b._pane?.hasFocus == true) return identical(b, bar) && bar._live;
  }
  final live = [
    for (final b in _bars)
      if (b._live) b,
  ];
  if (live.isEmpty) return false;
  for (final b in live) {
    if (b._pane != null && identical(b._pane, _recentPane)) {
      return identical(b, bar);
    }
  }
  return identical(live.first, bar);
}

/// Marks a chat pane for [ApprovalBar]: with several panes on screen, 1, 2
/// and 3 go to the bar of the pane that has focus, or failing that the pane
/// focused last. Wrap each pane in one.
class ApprovalKeyPane extends StatefulWidget {
  /// Creates the marker around [child].
  const ApprovalKeyPane({super.key, required this.child});

  /// The pane.
  final Widget child;

  /// The marker's focus node above [context], if any.
  static FocusNode? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PaneScope>()?.node;

  @override
  State<ApprovalKeyPane> createState() => _ApprovalKeyPaneState();
}

class _ApprovalKeyPaneState extends State<ApprovalKeyPane> {
  final _node = FocusNode(
    debugLabel: 'approval key pane',
    canRequestFocus: false,
    skipTraversal: true,
  );

  @override
  void initState() {
    super.initState();
    _node.addListener(_changed);
  }

  void _changed() {
    if (_node.hasFocus) _recentPane = _node;
  }

  @override
  void dispose() {
    if (identical(_recentPane, _node)) _recentPane = null;
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _PaneScope(
    node: _node,
    child: Focus(focusNode: _node, child: widget.child),
  );
}

class _PaneScope extends InheritedWidget {
  const _PaneScope({required this.node, required super.child});
  final FocusNode node;
  @override
  bool updateShouldNotify(_PaneScope old) => node != old.node;
}
