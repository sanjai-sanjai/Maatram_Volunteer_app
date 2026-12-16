import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../backend/auth_store.dart';

/// React `navigate({ to })` pushes onto browser history; mirror that so the
/// Android back button behaves like the browser back button.
void navTo(BuildContext context, String path) => context.push(path);

/// Replace the whole stack (used where returning would replay a transient
/// screen such as the splash video).
void navReplace(BuildContext context, String path) => context.go(path);

/// The address of a login step for [maatramId]. [sent] marks that the code is
/// already on its way to the email on file.
String loginStep(String path, String maatramId, {bool sent = false}) => Uri(
  path: path,
  queryParameters: {'id': maatramId, if (sent) 'sent': '1'},
).toString();

/// React `BackButton`: explicit target if given, otherwise `history.back()`.
void navBack(BuildContext context, [String? to]) {
  if (to != null) {
    context.push(to);
  } else if (context.canPop()) {
    context.pop();
  } else {
    context.go(AuthStore.I.signedIn ? AuthStore.I.home : '/welcome');
  }
}
