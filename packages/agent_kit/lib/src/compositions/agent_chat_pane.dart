// AgentChatPane: one chat, fed by an AgentBackend.
//
// It owns a ChatFeed for [AgentChatPane.chatId] and closes it on dispose; when
// the id (or the backend) changes it closes that feed and opens the next. It
// draws the header, the transcript and the dock (pending approvals, the
// pending question, queued inputs, the composer), and sends every command
// through the backend. This is the only widget in the kit, with
// AgentWorkbench, that calls a backend.
//
// Optional controls the backend lacks (by its capabilities) are left out.
// Sending, stopping and approval decisions stay drawn but disabled when the
// backend lacks their capabilities, unless the host overrides paneActions.
// Controls a host turns off with [AgentPaneActions] (a read-only view) stay
// drawn but disabled, and nothing reaches the backend through them.
// A typed backend error shows as one dismissible line above the composer,
// never a modal.

import 'dart:async';
import 'dart:math' as math;

import 'package:agent_kit_core/agent_kit_core.dart';
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import '../chrome/chrome.dart';
import '../composer/composer.dart';
import '../composer/composer_parts.dart' show KitButton;
import '../theme/kit_tokens.dart';
import '../theme/theme.dart';
import '../transcript/transcript.dart';

/// Overrides which of the pane's actions work. Without an override, the pane
/// derives these actions from the backend's [KitCapabilities]. A host that
/// can show a chat but not drive it passes [readOnly].
///
/// A turned-off action stays on screen, drawn disabled, and cannot be invoked
/// (not by tap, key or the semantics action). Messages, pending approvals and
/// the rest of the dock are still shown. An explicit override takes precedence
/// over the backend's send, cancel and approve capabilities.
///
/// Only the actions named here are covered: the other commands (answering a
/// question, the queue, undo, resume, fork, archive and the model and
/// workspace picks) still follow the capabilities alone, so a read-only host
/// also reports those as missing.
class AgentPaneActions {
  /// Creates the set; everything is on unless turned off.
  const AgentPaneActions({
    this.send = true,
    this.stop = true,
    this.decide = true,
  });

  /// Every action works, regardless of the backend's capabilities.
  static const all = AgentPaneActions();

  /// Messages and approvals are shown; sending, stopping and deciding are off.
  static const readOnly = AgentPaneActions(
    send: false,
    stop: false,
    decide: false,
  );

  /// Whether the composer can send (Send and Enter).
  final bool send;

  /// Whether Stop, shown while the agent runs, can cancel the run.
  final bool stop;

  /// Whether a pending approval can be approved, approved for the session or
  /// denied.
  final bool decide;
}

/// The pane's spacing. The defaults are the kit's own; a host whose screens
/// have their own rhythm passes its values so the pane lays out the same.
@immutable
class PaneMetrics {
  /// Creates metrics; every field defaults to the kit's value.
  const PaneMetrics({
    this.gutter = 16,
    this.rowGap = 14,
    this.listPadding,
    this.gapBefore,
    this.dockPadding = const EdgeInsets.only(top: Space.md, bottom: Space.lg),
    this.dockGutter = 16,
  });

  /// The space left and right of the transcript column, inside the content
  /// width.
  final double gutter;

  /// The space above every transcript row after the first.
  final double rowGap;

  /// The transcript's padding; null keeps the list's own default.
  final EdgeInsets? listPadding;

  /// A different gap above a row (see `TranscriptList.gapBefore`).
  final double? Function(String? previousId, String id)? gapBefore;

  /// The padding around the dock (approvals, queue, composer).
  final EdgeInsets dockPadding;

  /// The space left and right of the dock, outside the content width.
  final double dockGutter;
}

/// What [AgentChatPane.transcriptBuilder] gets besides the snapshot: the
/// pane's wiring, so a host that draws its own transcript keeps it.
@immutable
class PaneTranscriptSlot {
  /// Creates the slot values.
  const PaneTranscriptSlot({
    required this.actions,
    required this.controller,
    required this.contentWidth,
    required this.metrics,
    required this.layout,
    required this.inserts,
    required this.trailing,
  });

  /// The transcript actions with the backend's commands wired in.
  final TranscriptActions actions;

  /// The controller the pane's own list would use. A list that takes it
  /// reports the follow state and anchor to it.
  final TranscriptController controller;

  /// The width of the content column.
  final double contentWidth;

  /// The pane's metrics.
  final PaneMetrics metrics;

  /// The pane's turn layout.
  final TurnLayout layout;

  /// The pane's extra entries (resolved questions).
  final List<TranscriptInsert> inserts;

  /// The pane's trailing notice (an interrupted run), or null.
  final Widget? trailing;
}

/// What [AgentChatPane.composerBuilder] gets: the pane's state and its wired
/// commands, so a host composer keeps sending, stopping and the picks working
/// through the backend. A host that draws a different composer passes these
/// to [AgentComposer] and adds its own chips, pickers and keys.
@immutable
class PaneComposerSlot {
  /// Creates the slot values.
  const PaneComposerSlot({
    required this.snapshot,
    required this.draft,
    required this.running,
    required this.canSend,
    required this.submit,
    required this.onStop,
    required this.models,
    required this.modelId,
    required this.onModelChanged,
    required this.modelTitle,
    required this.profiles,
    required this.profileId,
    required this.onProfileChanged,
    required this.mode,
    required this.showModeToggle,
    required this.onModeChanged,
    required this.controller,
    required this.placeholder,
  });

  /// The chat's snapshot; an empty one for a draft.
  final ChatSnapshot snapshot;

  /// Whether this is a draft: no chat yet. The first [submit] creates it.
  final bool draft;

  /// Whether the agent is running.
  final bool running;

  /// Whether the composer can send ([AgentPaneActions.send], and for a
  /// draft the `createChat` capability).
  final bool canSend;

  /// Sends the submission: creates the chat first for a draft. Gives back
  /// whether it worked; on a failure the pane shows its error line.
  final Future<bool> Function(ComposerSubmission submission) submit;

  /// Stops the run; null when stopping is off.
  final VoidCallback? onStop;

  /// The model choices (the current one included); empty when the backend
  /// has no model pick.
  final List<KitChoice> models;
  final String? modelId;
  final ValueChanged<KitChoice>? onModelChanged;
  final String modelTitle;

  /// The profile choices (the pane draws them in the composer's workspace
  /// slot); empty when the backend has none.
  final List<KitChoice> profiles;
  final String? profileId;
  final ValueChanged<KitChoice>? onProfileChanged;

  /// Steer or queue, and whether the toggle shows (the `steer` capability).
  final ComposerMode mode;
  final bool showModeToggle;
  final ValueChanged<ComposerMode> onModeChanged;

  /// The draft text. The pane clears it when it switches chats.
  final TextEditingController controller;

  /// The pane's own placeholder text.
  final String placeholder;
}

/// A chat: header, transcript and dock, driven by [backend].
class AgentChatPane extends StatefulWidget {
  /// Creates the pane for [chatId].
  const AgentChatPane({
    super.key,
    required this.backend,
    required this.chatId,
    this.onChatCreated,
    this.draftTitle,
    this.composerBuilder,
    this.now,
    this.showCrewStrip = true,
    this.showApprovalNote = true,
    this.sideBuilder,
    this.workspaceShown = false,
    this.onToggleWorkspace,
    this.onSnapshot,
    this.onOpenChat,
    this.onChatsChanged,
    this.statusDetail,
    this.transcriptActions = const TranscriptActions(),
    this.mentions,
    this.onReviewApproval,
    this.onOpenAgent,
    this.onOpenJob,
    this.onOpenContext,
    this.contentWidth = 720,
    this.turnLayout = TurnLayout.chronological,
    this.metrics = const PaneMetrics(),
    this.showHeader = true,
    this.headerBuilder,
    this.transcriptBuilder,
    this.transcriptController,
    AgentPaneActions? paneActions,
  }) : _paneActionsOverride = paneActions;

  /// Where the chat lives.
  final AgentBackend backend;

  /// The chat to show. Changing it switches feeds. Null is a draft: no chat
  /// yet, an empty transcript and a working composer; the first send creates
  /// the chat (`createChat`, then `send`) and calls [onChatCreated], and the
  /// host then shows the pane with that id. A draft needs the `createChat`
  /// capability to send.
  final String? chatId;

  /// A draft's first send created chat [id] (and sent the message): show it.
  final ValueChanged<String>? onChatCreated;

  /// The title for a chat created from a draft, from the first message. By
  /// default the first line, cut at 60 characters with an ellipsis.
  final String Function(String text)? draftTitle;

  /// Replaces the composer in the dock (chips, pickers, placeholders and keys
  /// of the host's own). Gets the pane's state and wired commands as a
  /// [PaneComposerSlot]. The approval bars, the question prompt, the queue
  /// and the error line stay the pane's.
  final Widget Function(BuildContext context, PaneComposerSlot slot)?
  composerBuilder;

  /// Replaces the wall clock for ages (tests, the gallery).
  final DateTime? now;

  /// Whether the crew strip shows under the header when the chat has child
  /// agents or jobs.
  final bool showCrewStrip;

  /// Whether approval cards offer "Add note". Off for a backend that does not
  /// carry a note on approve.
  final bool showApprovalNote;

  /// The column beside the transcript at the expanded size (the crew ledger).
  /// It gets the snapshot; null from the builder, or no builder, means no
  /// column. The pane sizes the grid as the mockup does: the content column
  /// and a 252 px side column, 40 px apart.
  final Widget? Function(BuildContext context, ChatSnapshot snapshot)?
  sideBuilder;

  /// The state of the header's workspace toggle.
  final bool workspaceShown;

  /// Called by the header's workspace button; null leaves the button out.
  final VoidCallback? onToggleWorkspace;

  /// Called with each new snapshot, for a host that mirrors the chat's state.
  final ValueChanged<ChatSnapshot>? onSnapshot;

  /// A fork was made: open this chat.
  final ValueChanged<String>? onOpenChat;

  /// The chat list may have changed (the chat was archived).
  final VoidCallback? onChatsChanged;

  /// The text after the status pill's label. By default, "edit approval" for
  /// a pending approval and "3 agents" for a run with child agents.
  final String? Function(ChatSnapshot snapshot)? statusDetail;

  /// What the transcript's rows open. The pane adds Undo itself, from the
  /// backend's `editUndo` capability.
  final TranscriptActions transcriptActions;

  /// Where `@` mentions in the composer come from.
  final MentionSource? mentions;

  /// "Review diff" on an approval.
  final ValueChanged<Approval>? onReviewApproval;

  /// A crew strip chip was opened.
  final ValueChanged<ChildAgent>? onOpenAgent;
  final ValueChanged<BackgroundJob>? onOpenJob;

  /// Opens the Context pane on Now: the header's context meter and the
  /// compaction marker's View call it. Null leaves both inert (the meter is
  /// then a plain readout).
  final VoidCallback? onOpenContext;

  /// The width of the content column.
  final double contentWidth;

  /// How a turn's items are ordered in the transcript.
  final TurnLayout turnLayout;

  /// The pane's spacing.
  final PaneMetrics metrics;

  /// Whether the pane draws its [ChatHeader]. A host that has its own header
  /// above the pane turns it off.
  final bool showHeader;

  /// Replaces the [ChatHeader] (when [showHeader] is on). Gets the snapshot.
  final Widget Function(BuildContext context, ChatSnapshot snapshot)?
  headerBuilder;

  /// Replaces the transcript list: a host that draws the history another way
  /// (an outline, a compacted view) builds it here. The dock, the header and
  /// the pane's commands stay the pane's. Gets the snapshot and the pane's
  /// wiring ([PaneTranscriptSlot]).
  final Widget Function(
    BuildContext context,
    ChatSnapshot snapshot,
    PaneTranscriptSlot slot,
  )?
  transcriptBuilder;

  /// A transcript controller the host owns (to read the anchor, or jump to
  /// the latest). The pane never disposes it. Without one, the pane makes its
  /// own.
  final TranscriptController? transcriptController;

  /// Overrides which actions work. When omitted, send, stop and approval
  /// decisions follow the backend's send, cancel and approve capabilities.
  /// [AgentPaneActions.readOnly] disables all three; [AgentPaneActions.all]
  /// explicitly enables them even if the backend omits those capabilities.
  AgentPaneActions get paneActions =>
      _paneActionsOverride ??
      AgentPaneActions(
        send: backend.capabilities.has(KitCapability.send),
        stop: backend.capabilities.has(KitCapability.cancel),
        decide: backend.capabilities.has(KitCapability.approve),
      );

  final AgentPaneActions? _paneActionsOverride;

  @override
  State<AgentChatPane> createState() => _AgentChatPaneState();
}

class _DismissErrorIntent extends Intent {
  const _DismissErrorIntent();
}

class _AgentChatPaneState extends State<AgentChatPane> {
  static const _gap = KitSizes.chatGridGap;
  static const _sideWidth = KitSizes.chatSide;

  ChatFeed? _feed;
  StreamSubscription<ChatSnapshot>? _sub;
  ChatSnapshot? _snapshot;
  String? _loadError;
  String? _error;
  late ComposerMode _mode = _canSteer ? ComposerMode.steer : ComposerMode.queue;
  List<KitChoice> _models = const [];
  List<KitChoice> _profiles = const [];
  final TextEditingController _text = TextEditingController();
  final GlobalKey _composerKey = GlobalKey(debugLabel: 'chat pane composer');
  TranscriptController? _ownTranscript;
  TranscriptController get _transcript =>
      widget.transcriptController ??
      (_ownTranscript ??= TranscriptController());

  String get _id => widget.chatId ?? '';
  bool get _draft => widget.chatId == null;

  KitCapabilities get _caps => widget.backend.capabilities;
  bool get _canSteer => _caps.has(KitCapability.steer);
  AgentPaneActions get _paneActions => widget.paneActions;

  @override
  void initState() {
    super.initState();
    _open();
    _loadChoices();
  }

  @override
  void didUpdateWidget(AgentChatPane old) {
    super.didUpdateWidget(old);
    if (old.backend != widget.backend) {
      _close();
      _models = const [];
      _profiles = const [];
      _mode = _canSteer ? ComposerMode.steer : ComposerMode.queue;
      _open();
      _loadChoices();
    } else if (old.chatId != widget.chatId) {
      _close();
      // A draft that became its chat keeps the text a failed send gave back.
      if (old.chatId != null) _text.clear();
      _open();
    }
  }

  @override
  void dispose() {
    _close();
    _text.dispose();
    _ownTranscript?.dispose();
    super.dispose();
  }

  // ----------------------------------------------------------------- feed

  void _open() {
    final id = widget.chatId;
    if (id == null) {
      _snapshot = ChatSnapshot(chatId: '');
      _loadError = null;
      _error = null;
      return;
    }
    final feed = ChatFeed(widget.backend, id);
    _feed = feed;
    _snapshot = null;
    _loadError = null;
    _error = null;
    _sub = feed.snapshots.listen(
      (snap) {
        if (!mounted || _feed != feed) return;
        setState(() => _snapshot = snap);
        widget.onSnapshot?.call(snap);
      },
      onError: (Object error, StackTrace stack) {
        if (!mounted || _feed != feed) return;
        setState(() => _error = _describe(error));
      },
    );
    feed.start().then<void>(
      (snap) {
        if (!mounted || _feed != feed || _snapshot != null) return;
        setState(() => _snapshot = snap);
        widget.onSnapshot?.call(snap);
      },
      onError: (Object error) {
        if (!mounted || _feed != feed) return;
        setState(() => _loadError = _describe(error));
      },
    );
  }

  void _close() {
    final feed = _feed;
    _feed = null;
    _sub?.cancel();
    _sub = null;
    if (feed != null) unawaited(feed.close());
  }

  void _retry() {
    _close();
    setState(_open);
  }

  Future<void> _loadChoices() async {
    final backend = widget.backend;
    try {
      if (_caps.has(KitCapability.models)) {
        final models = await backend.listModels();
        if (mounted && widget.backend == backend) {
          setState(() => _models = models);
        }
      }
      if (_caps.has(KitCapability.profiles)) {
        final profiles = await backend.listProfiles();
        if (mounted && widget.backend == backend) {
          setState(() => _profiles = profiles);
        }
      }
    } catch (_) {
      // The picks stay empty; the chat itself works without them.
    }
  }

  static String _describe(Object error) =>
      error is KitError ? error.message : 'Something went wrong.';

  /// Runs a backend command. A failure becomes the dock's error line.
  /// Whether it worked.
  Future<bool> _run(
    Future<void> Function() command, {
    VoidCallback? onFail,
  }) async {
    try {
      await command();
      if (mounted && _error != null) setState(() => _error = null);
      return true;
    } catch (error) {
      onFail?.call();
      if (mounted) setState(() => _error = _describe(error));
      return false;
    }
  }

  // ------------------------------------------------------------- commands

  static String _firstLine(String text) {
    final first = text.split('\n').first.trim();
    return first.length > 60 ? '${first.substring(0, 60)}…' : first;
  }

  Future<bool> _submit(ComposerSubmission s) {
    if (!_paneActions.send) return Future.value(false);
    final backend = widget.backend;
    var id = widget.chatId;
    String? created;
    return _run(
      () async {
        if (id == null) {
          if (!_caps.has(KitCapability.createChat)) {
            throw const KitUnsupported(
              KitCapability.createChat,
              'Starting a chat isn’t available.',
            );
          }
          final chat = await backend.createChat(
            title: (widget.draftTitle ?? _firstLine)(s.text),
          );
          created = id = chat.id;
        }
        final chatId = id!;
        switch (s.delivery) {
          case ComposerDelivery.send:
            await backend.send(chatId, s.text, refs: s.refs);
          case ComposerDelivery.steer:
            if (_canSteer) {
              await backend.steer(chatId, s.text, refs: s.refs);
            } else {
              await backend.followup(chatId, s.text, refs: s.refs);
            }
          case ComposerDelivery.followup:
            await backend.followup(chatId, s.text, refs: s.refs);
        }
      },
      onFail: () {
        // Give the text back instead of losing it.
        if (_text.text.isEmpty) _text.text = s.text;
        // The chat exists even though the send failed: show it.
        final made = created;
        if (made != null) widget.onChatCreated?.call(made);
      },
    ).then((worked) {
      final made = created;
      if (worked && made != null) widget.onChatCreated?.call(made);
      return worked;
    });
  }

  TranscriptActions _actions() {
    final a = widget.transcriptActions;
    final backend = widget.backend;
    return TranscriptActions(
      markdown: a.markdown,
      onReviewDiff: a.onReviewDiff,
      onUndo: _caps.has(KitCapability.editUndo)
          ? (edit) async {
              final worked = await _run(() => backend.undoEdit(_id, edit.id));
              if (!worked) throw StateError('Undo failed');
            }
          : null,
      onOpenFile: a.onOpenFile,
      onOpenOutput: a.onOpenOutput,
      onOpenChild: a.onOpenChild,
      onLinkTap: a.onLinkTap,
      onRefTap: a.onRefTap,
      onViewContext: widget.onOpenContext ?? a.onViewContext,
      onAnswerChildQuestion: _caps.has(KitCapability.answerChildQuestion)
          ? (childId, questionId, text) => _run(
              () => backend.answerChildQuestion(_id, childId, questionId, text),
            )
          : null,
      onResume: _caps.has(KitCapability.resume)
          ? () => _run(() => backend.resume(_id))
          : null,
      onRewind: _caps.has(KitCapability.rewind)
          ? (message) => _run(() => backend.rewind(_id, message.id))
          : null,
      onReviewChanges: a.onReviewChanges,
      summaryOf: a.summaryOf,
      activityFooter: a.activityFooter,
      finishedActivityOpen: a.finishedActivityOpen,
      openEveryEdit: a.openEveryEdit,
      itemBuilder: a.itemBuilder,
      now: widget.now ?? a.now,
    );
  }

  List<ChromeMenuItem> _menu() => [
    if (_caps.has(KitCapability.fork))
      ChromeMenuItem(
        'Fork chat',
        () => _run(() async {
          final chat = await widget.backend.fork(_id);
          widget.onOpenChat?.call(chat.id);
        }),
      ),
    if (_caps.has(KitCapability.archive))
      ChromeMenuItem(
        'Archive chat',
        () => _run(() async {
          await widget.backend.archive(_id);
          widget.onChatsChanged?.call();
        }),
        separatorBefore: true,
      ),
  ];

  // The header's pill says the status alone, as in the mockup; a host can add
  // a detail through [AgentChatPane.statusDetail].
  String? _detail(ChatSnapshot snap) => widget.statusDetail?.call(snap);

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) =>
      ApprovalKeyPane(child: Builder(builder: _buildPane));

  Widget _buildPane(BuildContext context) {
    final snap = _snapshot;
    if (snap == null) return _placeholder(context);
    final running = snap.run?.isActive ?? false;
    final strip =
        widget.showCrewStrip &&
        (snap.children.isNotEmpty || snap.jobs.isNotEmpty);
    final side = widget.sideBuilder?.call(context, snap);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showHeader)
          widget.headerBuilder?.call(context, snap) ??
              ChatHeader(
                chat: _summary(snap),
                branch: snap.workspace?.branch,
                worktree: snap.workspace?.worktree,
                usage: snap.usage,
                statusDetail: _detail(snap),
                workspaceShown: widget.workspaceShown,
                onToggleWorkspace: widget.onToggleWorkspace,
                menuItems: _menu(),
                hideEmptyMenu: true,
                onOpenContext: snap.context == null
                    ? null
                    : widget.onOpenContext,
              ),
        if (strip)
          CrewStrip(
            agents: snap.children,
            jobs: snap.jobs,
            now: widget.now,
            onOpenAgent: widget.onOpenAgent,
            onOpenJob: widget.onOpenJob,
          ),
        Expanded(
          child: side == null
              ? _main(context, snap, running, widget.contentWidth)
              : _grid(context, snap, running, side),
        ),
      ],
    );
  }

  ChatSummary _summary(ChatSnapshot snap) {
    final s = ChatSummary.of(snap);
    return snap.title.isEmpty
        ? ChatSummary(
            id: s.id,
            title: 'New chat',
            status: s.status,
            workspace: s.workspace,
            runningChildren: s.runningChildren,
          )
        : s;
  }

  Widget _placeholder(BuildContext context) {
    final failed = _loadError;
    if (failed != null) {
      return Semantics(
        liveRegion: true,
        container: true,
        child: EmptyState(
          title: 'Couldn’t load this chat',
          message: failed,
          action: KitButton(label: 'Retry', onTap: _retry),
        ),
      );
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: Semantics(
          liveRegion: true,
          label: 'Loading the chat',
          child: Text(
            'Loading…',
            style: ts(context.bb.typeScale.ui, context.bb.faint),
          ),
        ),
      ),
    );
  }

  /// The mockup's stage grid with a side column:
  /// `minmax(16, 1fr) minmax(0, 720) 252 .5fr`, 40 px apart.
  Widget _grid(
    BuildContext context,
    ChatSnapshot snap,
    bool running,
    Widget side,
  ) {
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final room = w - 3 * _gap - _sideWidth - Space.lg;
        if (!box.hasBoundedWidth || room < KitSizes.chatGridMinContent) {
          return _main(context, snap, running, widget.contentWidth);
        }
        final content = math.min(widget.contentWidth, room);
        final free = w - 3 * _gap - _sideWidth - content;
        final left = math.max(Space.lg, free * KitSizes.chatGridLeftShare);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The main column carries Space.lg of padding on both sides.
            Gap(left + _gap - Space.lg),
            SizedBox(
              width: content + 2 * Space.lg,
              child: _main(context, snap, running, content),
            ),
            const Gap(_gap - Space.lg),
            SizedBox(
              width: _sideWidth,
              child: Padding(
                padding: const EdgeInsets.only(top: Space.xxl),
                child: SingleChildScrollView(child: side),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _main(
    BuildContext context,
    ChatSnapshot snap,
    bool running,
    double contentWidth,
  ) {
    final t = context.bb;
    // The run outcome is the fallback for snapshots without the item.
    final interrupted =
        !running &&
        snap.run?.outcome == RunOutcome.interrupted &&
        !snap.items.any((i) => i is InterruptedItem);
    final m = widget.metrics;
    final trailing = interrupted
        ? InterruptedNotice(
            onResume: _caps.has(KitCapability.resume)
                ? () => _run(() => widget.backend.resume(_id))
                : null,
          )
        : null;
    final slot = widget.transcriptBuilder;
    final transcript = slot != null
        ? slot(
            context,
            snap,
            PaneTranscriptSlot(
              actions: _actions(),
              controller: _transcript,
              contentWidth: contentWidth,
              metrics: m,
              layout: widget.turnLayout,
              inserts: _inserts(snap),
              trailing: trailing,
            ),
          )
        : TranscriptList(
            key: ValueKey('transcript-$_id'),
            items: snap.items,
            plan: snap.plan,
            inserts: _inserts(snap),
            actions: _actions(),
            running: running,
            controller: _transcript,
            layout: widget.turnLayout,
            contentWidth: contentWidth,
            gutter: m.gutter,
            rowGap: m.rowGap,
            gapBefore: m.gapBefore,
            padding: m.listPadding,
            trailing: trailing,
          );
    return LayoutBuilder(
      builder: (context, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: snap.stale
                ? Opacity(opacity: Alpha.muted, child: transcript)
                : transcript,
          ),
          // The dock may take the whole pane, no more: a short pane (a phone
          // with the keyboard open) scrolls the cards instead of overflowing.
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: box.maxHeight),
            child: Padding(
              // A short pane (a phone with the keyboard open) spends less on
              // the dock's own padding.
              padding: box.maxHeight - m.dockPadding.vertical < _shortDock
                  ? m.dockPadding.copyWith(
                      top: math.min(m.dockPadding.top, Space.xs),
                      bottom: math.min(m.dockPadding.bottom, Space.sm),
                    )
                  : m.dockPadding,
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: contentWidth + 2 * m.dockGutter,
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: m.dockGutter),
                    child: _dock(context, t, snap, running),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Resolved questions, placed after the last item that was there when the
  /// request was made.
  List<TranscriptInsert> _inserts(ChatSnapshot snap) {
    final out = <TranscriptInsert>[];
    for (final q in snap.questions) {
      if (q.isPending) continue;
      String? after;
      for (final item in snap.items) {
        final at = item.at;
        if (at != null && !at.isAfter(q.requestedAt)) after = item.id;
      }
      out.add(
        TranscriptInsert(
          id: 'question-${q.id}',
          afterItemId: after,
          child: QuestionAnswerLines(question: q),
        ),
      );
    }
    return out;
  }

  Widget _dock(
    BuildContext context,
    BbTheme t,
    ChatSnapshot snap,
    bool running,
  ) {
    final backend = widget.backend;
    final id = _id;
    final approvals = snap.pendingApprovals.toList();
    final question = _caps.has(KitCapability.questions)
        ? snap.pendingQuestions.firstOrNull
        : null;
    bool composerEmpty() => _text.text.trim().isEmpty;
    final profiles = _caps.has(KitCapability.profiles)
        ? _withCurrent(_profiles, snap.profile)
        : const <KitChoice>[];
    final models = _caps.has(KitCapability.models)
        ? _withCurrent(_models, snap.model)
        : const <KitChoice>[];
    // The cards share what height is left above the composer, each
    // scrolling its own body; the composer keeps its size.
    final cards = <Widget>[
      for (var i = 0; i < approvals.length; i++) ...[
        Flexible(
          key: ValueKey('approval-${approvals[i].id}'),
          child: ApprovalBar(
            key: ValueKey('approval-${approvals[i].id}'),
            approval: approvals[i],
            now: widget.now,
            composerEmpty: composerEmpty,
            captureKeys: i == 0,
            position: i + 1,
            total: approvals.length,
            onReview:
                widget.onReviewApproval == null || approvals[i].diff == null
                ? null
                : () => widget.onReviewApproval!(approvals[i]),
            enabled: _paneActions.decide,
            allowNote: widget.showApprovalNote,
            onDecide: (decision) {
              if (!_paneActions.decide) return;
              _run(() => backend.decideApproval(id, approvals[i].id, decision));
            },
          ),
        ),
        const Gap(Space.sm),
      ],
      if (question != null) ...[
        Flexible(
          key: ValueKey('question-${question.id}'),
          child: QuestionPrompt(
            key: ValueKey('question-${question.id}'),
            question: question,
            now: widget.now,
            composerEmpty: composerEmpty,
            captureKeys: approvals.isEmpty,
            onAnswer: (answers) =>
                _run(() => backend.answerQuestion(id, question.id, answers)),
          ),
        ),
        const Gap(Space.sm),
      ],
    ];
    final extras = <Widget>[
      for (final input in snap.queue) ...[
        QueuedRow(
          key: ValueKey('queued-${input.id}'),
          input: input,
          hideUnavailable: true,
          onSendNow: _caps.has(KitCapability.sendQueuedNow)
              ? (i) => _run(() => backend.sendQueuedNow(id, i.id))
              : null,
          onEdit: _caps.has(KitCapability.queueEdit)
              ? (i, text) => _run(() => backend.editQueued(id, i.id, text))
              : null,
          onRemove: _caps.has(KitCapability.queueEdit)
              ? (i) => _run(() => backend.removeQueued(id, i.id))
              : null,
        ),
        const Gap(Space.sm),
      ],
      if (_error != null) ...[
        Actions(
          actions: {
            _DismissErrorIntent: IntentAction<_DismissErrorIntent>(
              (_, _) => setState(() => _error = null),
            ),
          },
          child: NoticeBanner(
            message: _error!,
            kind: NoticeKind.danger,
            compact: true,
            intent: const _DismissErrorIntent(),
          ),
        ),
        const Gap(Space.sm),
      ],
    ];
    final strip = running && !_draft
        ? Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: LiveStrip(
              status: LiveStatus.of(snap),
              now: widget.now,
              onStop: _paneActions.stop
                  ? () => _run(() => backend.cancel(id))
                  : null,
            ),
          )
        : null;
    return LayoutBuilder(
      builder: (context, box) {
        // A short dock (a phone with the keyboard open) lets the composer
        // scroll when even it does not fit, but it takes its height before
        // the cards do. It has no room for the strip either: Stop then sits
        // in the composer.
        final short = box.maxHeight < _shortDock;
        return _dockColumn(
          short: short,
          height: box.maxHeight,
          cards: cards,
          extras: extras,
          strip: short ? null : strip,
          composer: _composer(
            context,
            snap,
            running,
            models,
            profiles,
            stopInComposer: short || strip == null,
          ),
        );
      },
    );
  }

  /// Below this dock height the composer is capped to the dock and scrolls.
  static const _shortDock = 480.0;

  Widget _dockColumn({
    required bool short,
    required double height,
    required List<Widget> cards,
    required List<Widget> extras,
    required Widget? strip,
    required Widget composer,
  }) {
    // One key whether the composer sits in the column or in its scroll view,
    // so crossing the short-dock height keeps its state (focus, keyboard).
    composer = KeyedSubtree(key: _composerKey, child: composer);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (cards.isNotEmpty)
          Flexible(
            flex: 5,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: cards,
            ),
          ),
        if (extras.isNotEmpty)
          Flexible(
            child: SingleChildScrollView(
              primary: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: extras,
              ),
            ),
          ),
        ?strip,
        // The composer is laid out first, at its own height, so its whole
        // button row shows; the cards and the queue give way.
        if (short)
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: height),
            child: SingleChildScrollView(primary: false, child: composer),
          )
        else
          composer,
      ],
    );
  }

  Widget _composer(
    BuildContext context,
    ChatSnapshot snap,
    bool running,
    List<KitChoice> models,
    List<KitChoice> profiles, {
    required bool stopInComposer,
  }) {
    final backend = widget.backend;
    final id = _id;
    final canSend =
        _paneActions.send && (!_draft || _caps.has(KitCapability.createChat));
    final slot = PaneComposerSlot(
      snapshot: snap,
      draft: _draft,
      running: running,
      canSend: canSend,
      submit: _submit,
      onStop: _paneActions.stop
          ? () {
              if (!_paneActions.stop) return;
              _run(() => backend.cancel(id));
            }
          : null,
      models: models,
      modelId: snap.model,
      onModelChanged: (c) => _run(() => backend.setModel(id, c.id)),
      // A host with one default model sets it for every chat.
      modelTitle: _caps.has(KitCapability.defaultModel)
          ? 'Default model'
          : 'Model',
      profiles: profiles,
      profileId: snap.profile,
      onProfileChanged: (c) => _run(() => backend.setProfile(id, c.id)),
      mode: _mode,
      showModeToggle: _canSteer,
      onModeChanged: (m) => setState(() => _mode = m),
      controller: _text,
      placeholder: canSend ? 'Steer the agent…' : 'This chat is read-only.',
    );
    final build = widget.composerBuilder;
    if (build != null) return build(context, slot);
    return AgentComposer(
      onSubmit: slot.submit,
      running: slot.running,
      // The live strip above carries Stop.
      showStop: stopInComposer,
      canSend: slot.canSend,
      placeholder: slot.placeholder,
      onStop: slot.onStop,
      models: slot.models,
      modelId: slot.modelId,
      showModelPick: slot.models.isNotEmpty,
      modelTitle: slot.modelTitle,
      onModelChanged: slot.onModelChanged,
      workspaces: slot.profiles,
      workspaceId: slot.profileId,
      onWorkspaceChanged: slot.onProfileChanged,
      mentions: widget.mentions,
      mode: slot.mode,
      showModeToggle: slot.showModeToggle,
      onModeChanged: slot.onModeChanged,
      controller: slot.controller,
    );
  }

  /// [choices], plus the current one when the list does not hold it.
  static List<KitChoice> _withCurrent(List<KitChoice> choices, String? id) {
    if (id == null || choices.any((c) => c.id == id)) return choices;
    return [...choices, KitChoice(id: id, label: id)];
  }
}
