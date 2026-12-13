import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// React `navigate({ to })` pushes onto browser history; mirror that so the
/// Android back button behaves like the browser back button.
void navTo(BuildContext context, String path) => context.push(path);

/// Replace the whole stack (used where returning would replay a transient
/// screen such as the splash video).
void navReplace(BuildContext context, String path) => context.go(path);

/// React `BackButton`: explicit target if given, otherwise `history.back()`.
void navBack(BuildContext context, [String? to]) {
  if (to != null) {
    context.push(to);
  } else if (context.canPop()) {
    context.pop();
  } else {
    context.go('/welcome');
  }
}
