// The Intent a kit widget gives a bb_ui control when the control only runs a
// closure the widget already holds (a callback it was given). The widget
// places RunActions around the control to answer it.

import 'package:bb_ui/bb_ui.dart' show ControlSize, IntentAction;
import 'package:flutter/widgets.dart';

import '../composer/composer_parts.dart' show TouchArea;
import '../theme/theme.dart';

/// An Intent that carries the closure [RunActions] runs.
class RunIntent extends Intent {
  const RunIntent(this.run);

  final VoidCallback run;
}

/// Answers every [RunIntent] below it by running its closure; with [enabled]
/// false the controls below are drawn disabled. By touch the child gets a
/// touch area at least `ControlSize.md` tall, as a row action had before.
class RunActions extends StatelessWidget {
  const RunActions({super.key, this.enabled = true, required this.child});

  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) => Actions(
    actions: {
      RunIntent: IntentAction<RunIntent>(
        (i, _) => i.run(),
        enabled: (_) => enabled,
      ),
    },
    child: context.bb.touch
        ? TouchArea(minHeight: ControlSize.md.height, child: child)
        : child,
  );
}
