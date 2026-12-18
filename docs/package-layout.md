# Package layout and pinning

## Workspace

The root `pubspec.yaml` lists four Dart pub workspace members, each with
`resolution: workspace`:

```
packages/
  agent_kit_core/      pure Dart models, ChatReader and AgentBackend ports, capabilities, reducer, fake backend
  agent_kit_bubblepaw/ pure Dart BubblePaw stdio JSON-RPC adapter
  agent_kit/           Flutter agent widgets and compositions
apps/
  gallery/             agent scenes, scripted and optional live backend
```

`agent_kit` has one folder per widget group under `lib/src/` (see
[agent_kit and the gallery](agent-kit.md#package-structure)). `outline/` holds the
chapter presentation of a long chat: chapter cards, headings and section
dividers, the where-am-I strip, the contents and menus, and the
`OutlineController` a host owns for fold state and jumps. It works over plain
view models (`Outline`, `OutlineChapter`, `OutlineSection`) and host-supplied
`OutlineAction`s, needs nothing in `agent_kit_core`, and is exported through the
`agent_kit` barrel (README: `packages/agent_kit/lib/src/outline/README.md`).

The three library packages share version `0.22.0`; the gallery remains an
unpublished app. Local members use relative `path:` dependencies. The pure Dart
packages have their own strict analysis options; the root Flutter lint rules
cover the widget package and gallery. See [core](agent-kit-core.md),
[widgets and gallery](agent-kit.md) and the
[BubblePaw adapter](../packages/agent_kit_bubblepaw/README.md).

## Shared UI dependency

Product-neutral `bb_ui` and `bb_tokens` now live in
[BubbleBuffer/bb-ui](https://github.com/BubbleBuffer/bb-ui). Both `agent_kit` and
the gallery directly declare exactly this source:

```yaml
  bb_ui:
    git:
      url: https://github.com/BubbleBuffer/bb-ui
      ref: v0.19.1
      path: packages/bb_ui
```

`bb_tokens` comes through `bb_ui`'s relative path dependency in that repository.
Reach tokens through `package:bb_ui/tokens.dart` or its main barrel. A direct
`bb_tokens` entry pinned to a tag can conflict with its transitive source at the
resolved commit, so leave it transitive. The public token APIs, including
`KitLayout`, `KitMotion` and `KitInks`, remain available; `KitSpacing` and
`FormFactor` are gone in bb-ui 0.8 (use `Space`, and `Density` with
`SizeClass`). The pin is a commit of bb-ui's 0.8 line until its `v0.8.0` tag
exists; move both pins (and the plugin's `ref` in `analysis_options.yaml`) to
the tag then.

The bb-ui repository owns the vendored palette, colour generator, generated
colours, neutral package tests and neutral component gallery. Agent widgets
continue to read `BbTheme` roles derived from that palette. See
[bb_tokens colour workflow](https://github.com/BubbleBuffer/bb-ui/blob/v0.19.1/packages/bb_tokens/README.md).

## Consuming the kit

For the widgets, declare only `agent_kit`; its relative core dependency is
resolved within the same Git checkout:

```yaml
  agent_kit:
    git:
      url: https://github.com/BubbleBuffer/agent-kit.git
      ref: v0.19.1
      path: packages/agent_kit
```

For the adapter alone, use that URL and ref with
`path: packages/agent_kit_bubblepaw`. It also brings core transitively.

When a host needs multiple agent packages directly, pin every same-repository
entry to the **same full commit SHA**, including a direct core entry if one is
needed. A direct tag reference and a transitive path dependency resolved at a
SHA may be treated as different sources by Pub. For direct primitive imports,
declare `bb_ui` with the exact external source above; do not copy its sources
into an application.

CI's Git consumer check pins `agent_kit` at the pushed commit, leaves core
transitive and declares `bb_ui` directly using the same pinned source. It analyzes
imports from the agent widgets, primitives and token re-export.

## Fonts and goldens

Hosts bundle Atkinson Hyperlegible Next, Fragment Mono and Bricolage Grotesque.
The agent gallery retains its own files and OFL licences in
`apps/gallery/assets/fonts`. `agent_kit/testing.dart` loads those files and the
Lucide icon fonts for the agent tests. The agent gallery, test configuration and
all existing golden PNGs stay here; neutral-gallery goldens live in bb-ui.

## Releasing

1. Release the required bb-ui tag before updating its Git pin here. The
   current kit pins bb-ui by its tag (`ref: v0.19.1`).
2. Merge the agent-kit change with hosted CI green. Bump the three library
   versions together; the current release is `0.25.1`.
3. Tag the green commit on `main` as `v0.25.1` and push the tag. (Releases 0.20.0 to 0.21.1 were never tagged; the
   last tag on the remote before it is `v0.25.0`.)

### 0.25.1: hosts can turn the approve note off

- `AgentWorkbench.showApprovalNote`, `AgentChatPane.showApprovalNote` and
  `ApprovalBar.allowNote`, default on.
  A host whose backend does not carry a note on approve sets it to false, and
  the card no longer offers "Add note".

### 0.25.0: new chat look

- A live strip above the composer says what the agent does now (step, time,
  tokens, plan); Stop moves into it and the running composer is one row.
- An end-of-turn line (time worked, files changed, Review changes), thinking
  as its own collapsed line, command output as its last lines under the
  command, and consecutive edits as one card with the newest diff open.
- Long prompts fold at 8 lines, a sticky prompt shows when it scrolls off, and
  Jump to latest counts new items.
- Approvals show "1 of N" and take a note; a retry wait counts down.
- New optional host inputs: `RunWaiting.attempt`, `ApprovalDecision.reason`
  as an approval note, `TranscriptActions.onReviewChanges`,
  `TranscriptList.running`.
- At touch density the transcript's text actions and row headers take taps in
  a 44 dp area.

### 0.24.1: chat opens at its end, short screens, tap areas

- A chat opens on its last row. Before, the list could jump past its end and
  show an empty view for about half a second.
- On a short pane (a phone with the keyboard open) the composer keeps its whole
  button row, and the approval and question cards scroll as one.
- At touch density "Rewind from here", the x on a composer attachment and the
  context chips in a message take taps on at least 44 dp, and the crew chips
  over the whole height of their strip.

### 0.24.0: bb-ui 0.19.1, phone layout, context bars fixed

Phone layout (PR #81): the narrow chat header shows the title and the whole
status when they fit, else the context bar goes first, then the title is cut and
only "Waiting for you" and "Failed" keep their label (the other states shrink to
their mark); the composer's Steer/Queue is bb-ui's `Segmented` on touch and
Stop and Send sit on one row (wrapping when they do not fit), each in a 48 dp
touch area; the approval buttons keep their whole labels at 48 px (equal thirds
when they fit); a tool's own name is shown whole.

The kit moves to bb-ui `v0.18.0` (pinned by tag) and uses its widgets where
it had built the same thing by hand. Removed, with what to use instead:

| Removed | Use |
|---|---|
| `BbTheme.radii`, `BbRadii` | bb-ui's `Radii` (`Radii.md`, `Radii.ctl`, ...) |
| `BbTheme.motion`, `BbMotion` | bb-ui's `Motion` (`Motion.fast`, `Motion.ease`, ...); `KitMotion.standard.breathe` for the breathe loop |
| `SizeClassBuilder` | bb-ui's `AdaptiveLayout` (same `builder`; `sizeClassOf` stays) |

The workspace + menu is a bb-ui popover now: `AgentWorkspace` needs a
`Navigator` above it (as the composer's pick menus and the chat header
already do), the menu opens left-aligned under its + button, and Escape and a
tap outside close it as for any bb-ui popover. `ComposerGlyphs`' members are
`static final` (taken from bb-ui's `Ico`), so they are not const.

### bb-ui 0.19.1

The kit moves to bb-ui `v0.19.1` (pinned by tag, with the 0.18.0 changes
above in the same release) and uses its new controls where it had built the
same by hand. Removed, with what to use instead:

| Removed | Use |
|---|---|
| `ComposerPick` (`composer_pick.dart`) | bb-ui's `SelectButton` (`placeholder`, `menuHeader`, `detailOf`). The composer's model and workspace picks are `SelectButton`s whether or not a choice is selected; the title is the menu header and a choice's `detail` is the second line of its option (it was trailing text). |

Also changed, without public API changes: the Context pane's tabs are bb-ui's
`TabStrip` (underline tabs, one tab stop), the workspace dividers are
`ResizeHandle`s (they show a focus ring), the text answers of a question and of a
child question are `PlainField`s of two to eight (six) lines, the context meters
and the header's context bar are `ProgressBar`s, the chat's error line is a
compact `NoticeBanner`, and the chat's load failure, the workbench's empty list and the
context pane's empty state are `EmptyState`s. Text buttons in the context,
history and transcript widgets (Open, Undo, Review diff, Summary, Resume, Show messages) are `TextBtn`s at `ControlSize.xs`, the compact form with the same small text as the rows beside them; by touch they keep a tap area 32 px tall. `KitTextButton` was internal (not exported) and is gone. Glyphs bb-ui now has
(panel-left, git-branch, bot, history, reply, ...) are taken from `Ico`.

Fixed: the context meter (Now tab, header) and the compaction timeline's bars
drew no fill, since the hand-built bar sized its fill with a widget that
collapsed. They are `ProgressBar`s now and show the fill; the changed goldens
(`context_meter_states`, `context_pane_*`) are the guard.

### 0.23.1: chat fixes

- `agent_kit_bubblepaw` reads message and tool-result content that is a list of
  blocks (host protocol 5 and later). Before, such a message ended the event
  stream with an error, so the chat showed "Something went wrong." and could
  miss live updates.
- `AgentChatPane` scrolls the approval and question cards when the pane is
  short, for example with a phone's keyboard open, and the composer keeps its
  focus when the height changes.

### 0.23.0: bb-ui 0.15.2

The kit moves to bb-ui `v0.15.2` (pinned by tag). The upgrade is additive:
bb-ui 0.15 attaches semantics identifiers to controls for `bb_agent`, adds
`BbParts`/`BbPart.tapPoint`, and adds interactive mobile swipe-back
(`MobileNavigationGesture`, `pageRoute`, `pushScreen`), with no breaking API or
golden changes. Also includes PR #75, which hides host-generated user messages
(`origin: generated`) from the BubblePaw transcript.

### 0.22.0: bb-ui 0.14

The kit moves to bb-ui `v0.14.0` (pinned by tag). bb-ui 0.12 controls take an
`Intent` instead of a callback; the kit's public API and callbacks are
unchanged, and each widget answers its own intents internally (see "Intents
inside the widgets" in [agent-kit.md](agent-kit.md)). The goldens are
unchanged. `bb_ui_testing` is a dev dependency of `agent_kit`, with a
control-inventory test.

### 0.21.1

The context meter's legend labels wrap within their run instead of
overflowing a narrow meter at large text sizes (found by BubblePaw-Desktop's
adaptive matrix at 480 px with 2x text). No API change.

### 0.21.0: bb-ui 0.9

bb-ui 0.9 builds its tokens from the unified BubbleBuffer language:

- Weights are `Weight.regular`, `strong`, `display` and `displayStrong`;
  0.8's `medium`, `semibold` and `bold` became `strong` (`displayStrong` for
  bold in the display face).
- `AppColors.onAccent` is `accentInk`; the palette's old `accentInk` (accent
  text) is `accentText`. `dart run bb_lints:migrate` makes both renames by
  type, so the two colours cannot swap.
- Token values follow the design repository, so text is heavier and spacing
  and control heights move slightly; the goldens are re-rendered. The wide
  crew scene is 20 px taller to fit.

Hosts move from 0.20 by running the migrate tool while still on 0.20 (bb-ui
0.8), then bumping both pins.

### 0.20.0: bb-ui 0.8

A breaking release for hosts:

- `BbTheme` and `BbThemeScope` take `density:` (bb-ui's `Density`, default
  pointer) instead of `formFactor:`; `BbTheme.spacing`, `sizeMedium` and
  `sizeExpanded` are gone (use `Space`, `SizeClass.mediumWidth` and
  `SizeClass.expandedWidth`). New getters: `metrics` and `touch`.
- `SizeClass` and `SizeClassScope` are bb-ui's, re-exported by `agent_kit`.
  `SizeClass.of`/`maybeOf` became `sizeClassOf(context)` (expanded without a
  builder); `isMedium` and `isExpanded` come from the `KitSizeClass` extension.
- `KitIcon.size` is an `IconSize`; `RailShowButton.size` is a `ControlSize`.
- Sizes follow the density (touch controls are 44 px) and spacing snaps to
  bb-ui's scale, so screens move by a few pixels.
- Hosts that set `formFactor: FormFactor.forWidth(w)` now set
  `density: Density.forPlatform(defaultTargetPlatform)` (or touch for a
  phone-sized test window) and keep layout decisions on `SizeClass`.

Applications update their pins and lockfiles when adopting a release. This
workspace ignores its generated `pubspec.lock`.

## CI

`.github/workflows/ci.yml` runs formatting (with a patch artifact on failure),
`dart analyze --fatal-infos` at the workspace root (which also runs the
bb_lints plugin; `flutter analyze` and `dart analyze` with sub-directory
arguments skip it), widget/gallery tests, agent goldens, strict core analysis and
tests, and the Git consumer check on pushes. `bubblepaw.yml` analyzes and tests
the adapter, verifies it against a pinned public BubblePaw host, and builds the
gallery for web and Linux. Colour generation and neutral package CI run in
bb-ui; the `raw-colours` job here checks the kit's own source. `private-strings.yml` checks tracked files with the `PRIVATE_STRINGS`
secret, secret formats and personal tool-folder rules. All jobs run on
GitHub-hosted runners.
