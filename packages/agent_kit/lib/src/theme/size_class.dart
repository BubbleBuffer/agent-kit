// Size classes: layout by the width of the container, never the window.
//
// The classes and their scope are bb-ui's (`SizeClass`, `SizeClassScope` in
// bb_tokens, compact below `SizeClass.mediumWidth`, medium below
// `SizeClass.expandedWidth`); this adds the kit's lookups. The builder is bb-ui's
// `AdaptiveLayout`.

import 'package:bb_ui/tokens.dart';
import 'package:flutter/widgets.dart' show BuildContext;

export 'package:bb_ui/tokens.dart' show SizeClass, SizeClassScope;

/// The kit's questions about a [SizeClass].
extension KitSizeClass on SizeClass {
  bool get isMedium => this == SizeClass.medium;
  bool get isExpanded => this == SizeClass.expanded;
}

/// The class of the nearest [SizeClassScope] above [context] (an
/// [AdaptiveLayout] puts one), or [SizeClass.expanded] when there is none.
///
/// Unlike `context.sizeClass` this never falls back to the window: a kit
/// area without a builder lays out as the widest class.
SizeClass sizeClassOf(BuildContext context) =>
    context.dependOnInheritedWidgetOfExactType<SizeClassScope>()?.sizeClass ??
    SizeClass.expanded;
