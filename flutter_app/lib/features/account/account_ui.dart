import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/backend/auth_store.dart';
import '../../core/backend/live.dart';
import '../../core/data/mock_data.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';

/// Opens the file picker for an ID proof. Returns null if cancelled and throws
/// [FormatException] if the file can't be used.
Future<UploadFile?> pickIdProof() async {
  final f = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
  );
  if (f == null) return null;
  final file = UploadFile(f.name, await f.xFile.readAsBytes());
  final problem = file.problem;
  if (problem != null) throw FormatException(problem);
  return file;
}

void showMessage(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Runs an action that talks to the server. Shows the reason and returns false
/// if it fails.
Future<bool> attempt(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
    return true;
  } catch (e) {
    if (context.mounted) showMessage(context, accountError(e));
    return false;
  }
}

/// Clears the red dot. Called when the notification list is opened.
void markNotificationsRead(BuildContext context) {
  if (!Live.on || !hasUnread()) return;
  attempt(context, () => Live.I.change('mark_notifications_read'));
}

/// The demo always shows the dot; a real account only when something is new.
bool hasUnread() =>
    !Live.on ||
    jsonList(Live.I.snapshot['notifications']).any((n) => n['read'] == false);

/// Ends the session (if any) and returns to the Welcome screen.
Future<void> logOut(BuildContext context) async {
  try {
    await AuthStore.I.signOut();
  } catch (e) {
    if (context.mounted) showMessage(context, accountError(e));
    return;
  }
  if (context.mounted) navReplace(context, '/welcome');
}

/// On the login pages: goes on with the login saved on this device, so a new
/// code isn't needed every time the app is opened. Empty without one.
class SavedLogin extends StatelessWidget {
  const SavedLogin({super.key, this.admin = false});

  /// Whether this is the admin login page; each page offers its own accounts.
  final bool admin;

  @override
  Widget build(BuildContext context) {
    final auth = AuthStore.I;
    if (!auth.signedIn || auth.isAdmin != admin) return const SizedBox.shrink();
    return TextLink(
      'Already logged in? Continue as ${auth.profile?.name ?? auth.user!.email}',
      onTap: () => navTo(
        context,
        admin
            ? '/admin'
            : Live.on
            ? '/verified'
            : '/account',
      ),
    );
  }
}

/// Red inline message under a form.
class FormError extends StatelessWidget {
  const FormError(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: mqText(
          size: 12,
          weight: FontWeight.w600,
          color: MqColors.error,
          height: 1.4,
        ),
      ),
    ),
  );
}

/// Underlined secondary action.
class TextLink extends StatelessWidget {
  const TextLink(this.label, {super.key, required this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    child: Text(
      label,
      textAlign: TextAlign.center,
      style: mqText(
        size: 13,
        weight: FontWeight.w700,
        color: const Color(0xFF2A1B8F),
        decoration: TextDecoration.underline,
      ),
    ),
  );
}
