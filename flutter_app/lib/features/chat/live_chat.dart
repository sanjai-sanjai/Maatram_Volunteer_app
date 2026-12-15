import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/backend/community_feed.dart';
import '../../core/backend/live.dart';
import '../../core/data/mock_data.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/media/chat_media_capture.dart' show PlayableVoiceMessage;
import '../../shared/widgets/additional_shared.dart';
import '../account/account_ui.dart';
import 'chat_modals.dart';

/// Real messages and records from the database, drawn with the chat's own
/// pieces. Used when signed in; the demo keeps its sample conversation.

TextStyle _t(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = MqColors.ink,
  double? height,
}) => mqText(size: size, weight: weight, color: color, height: height);

/// A picture in a private bucket. The link is temporary and fetched on demand.
class PrivateImage extends StatelessWidget {
  const PrivateImage(
    this.bucket,
    this.path, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.label = 'Photo',
  });
  final String bucket, path, label;
  final double? width, height;
  final BoxFit fit;

  Widget _box(Widget child) => Container(
    width: width,
    height: height ?? 140,
    color: const Color(0xFFF1F5F9),
    alignment: Alignment.center,
    child: child,
  );

  /// Demo records point at pictures bundled with the app. Uploads never do: the
  /// database only accepts files from the sender's own folder.
  bool get _bundled => path.startsWith('/assets/');

  @override
  Widget build(BuildContext context) => _bundled
      ? EventPhoto(
          path,
          width: width,
          height: height,
          fit: fit,
          semanticLabel: label,
        )
      : _download();

  Widget _download() => FutureBuilder(
    future: Live.I.fileUrl(bucket, path),
    builder: (_, s) {
      final broken = _box(
        Text('Photo unavailable', style: _t(10, color: MqColors.muted)),
      );
      if (s.hasError) return broken;
      if (!s.hasData) {
        return _box(
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: MqColors.gold,
            ),
          ),
        );
      }
      return Image.network(
        s.data!,
        width: width,
        height: height,
        fit: fit,
        semanticLabel: label,
        errorBuilder: (_, _, _) => broken,
      );
    },
  );
}

/// Opens a private file in the browser or the phone's viewer.
Future<void> openPrivateFile(
  BuildContext context,
  String bucket,
  String path,
) => attempt(context, () async {
  final url = await Live.I.fileUrl(bucket, path);
  if (!await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) {
    throw const FormatException('This file could not be opened here.');
  }
});

Future<void> showPrivatePhoto(
  BuildContext context,
  String bucket,
  String path,
  String title,
) => showMaModal<void>(
  context,
  title: title,
  builder: (_) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(title, style: _t(15, weight: FontWeight.w800)),
      const SizedBox(height: 10),
      ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: PrivateImage(bucket, path, fit: BoxFit.contain, label: title),
      ),
    ],
  ),
);

bool _isPicture(String name) =>
    RegExp(r'\.(png|jpe?g|webp|gif)$', caseSensitive: false).hasMatch(name);

/// The inside of one chat bubble.
class LiveMessageBody extends StatelessWidget {
  const LiveMessageBody(this.m, {super.key, required this.onVote});
  final Json m;
  final ValueChanged<String> onVote;

  Widget _row(String icon, String title, String sub, VoidCallback? onTap) =>
      Semantics(
        button: onTap != null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: MqColors.yellowPale,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Lucide(icon, size: 22, color: MqColors.gold),
                const SizedBox(width: 8),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: _t(11, weight: FontWeight.w700)),
                      if (sub.isNotEmpty)
                        Text(sub, style: _t(9, color: MqColors.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _poll(Json p) {
    final mine = (p['userVoted'] as List).cast<String>();
    final total = p['totalVotes'] as num;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('${p['question']}', style: _t(12, weight: FontWeight.w700)),
        for (final o in jsonList(p['options'])) ...[
          const SizedBox(height: 6),
          MaAction(
            background: mine.contains(o['id']) ? MqColors.yellow : Colors.white,
            border: Border.all(
              color: mine.contains(o['id']) ? MqColors.yellow : MqColors.border,
            ),
            onTap: () => onVote('${o['id']}'),
            child: Row(
              children: [
                Expanded(child: Text('${o['text']}')),
                Text(
                  total == 0
                      ? '0%'
                      : '${((o['votes'] as num) / total * 100).round()}%',
                ),
                if (mine.contains(o['id'])) ...[
                  const SizedBox(width: 6),
                  const Lucide('Check', size: 15),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 6),
        Text(
          '$total vote${total == 1 ? '' : 's'}',
          style: _t(9, color: MqColors.muted),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final type = m['type'] as String;
    final text = '${m['text'] ?? ''}';
    final p = m[type] is Map ? m[type] as Json : const <String, dynamic>{};
    final name = '${p['name'] ?? 'File'}';
    Widget withText(Widget w) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        w,
        if (text.isNotEmpty) ...[const SizedBox(height: 6), Text(text)],
      ],
    );
    switch (type) {
      case 'poll':
        return _poll(p);
      case 'voice':
        return FutureBuilder(
          future: Live.I.fileUrl('community', '${p['path']}'),
          builder: (_, s) => s.hasError
              ? const Text('Voice note unavailable')
              : PlayableVoiceMessage(
                  audioPath: s.data,
                  duration: '${p['duration'] ?? ''}',
                  remote: true,
                ),
        );
      case 'media' || 'file':
        final path = '${p['path']}';
        if (_isPicture(name)) {
          return withText(
            Semantics(
              button: true,
              label: 'Open photo',
              child: GestureDetector(
                onTap: () =>
                    showPrivatePhoto(context, 'community', path, 'Photo'),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: PrivateImage(
                    'community',
                    path,
                    width: 230,
                    height: 170,
                  ),
                ),
              ),
            ),
          );
        }
        return withText(
          _row(
            type == 'media' ? 'Video' : 'FileText',
            name,
            '${fileSize(p['size'] as num? ?? 0)} · Tap to open',
            () => openPrivateFile(context, 'community', path),
          ),
        );
      case 'location':
        return withText(
          _row(
            'MapPin',
            '${p['name'] ?? 'Location'}',
            'Open in Maps',
            p['lat'] == null
                ? null
                : () => launchUrl(
                    Uri.parse(
                      'https://www.google.com/maps/search/?api=1&query=${p['lat']},${p['lng']}',
                    ),
                    mode: LaunchMode.externalApplication,
                  ),
          ),
        );
      case 'meeting':
        final link = '${p['link'] ?? ''}';
        final web = link.startsWith('https://') || link.startsWith('http://');
        return withText(
          _row(
            'CalendarDays',
            '${p['title'] ?? 'Meeting'}',
            [
              '${p['date'] ?? ''}',
              '${p['time'] ?? ''}',
              if (web) 'Tap to join',
            ].where((s) => s.isNotEmpty).join(' · '),
            web
                ? () => launchUrl(
                    Uri.parse(link),
                    mode: LaunchMode.externalApplication,
                  )
                : null,
          ),
        );
      case 'announcement':
        final title = '${p['title'] ?? ''}';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Lucide('Megaphone', size: 15, color: MqColors.gold),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    title.isEmpty ? 'Announcement' : title,
                    style: _t(12, weight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(text),
          ],
        );
    }
    return Text(text);
  }
}

// ---------------------------------------------------------------------------
// Detail sheets
// ---------------------------------------------------------------------------

Widget _sheet({
  required String icon,
  required String title,
  required String sub,
  required List<Widget> body,
  required List<Widget> foot,
}) => Column(
  mainAxisSize: MainAxisSize.min,
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    AssignedModalHead(
      icon: icon,
      iconBg: const Color(0xFFFEF3C7),
      iconColor: const Color(0xFFD97706),
      title: title,
      sub: sub,
    ),
    Flexible(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: body,
        ),
      ),
    ),
    AssignedModalFoot(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      background: Colors.white,
      children: foot,
    ),
  ],
);

Widget _fact(String label, String value) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 6),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 110,
        child: Text(label, style: _t(11, color: MqColors.muted)),
      ),
      Expanded(
        child: Text(value, style: _t(12, weight: FontWeight.w700)),
      ),
    ],
  ),
);

Widget _reason(String text) => Container(
  margin: const EdgeInsets.only(bottom: 14),
  padding: const EdgeInsets.all(12),
  decoration: BoxDecoration(
    color: const Color(0xFFFEF2F2),
    border: Border.all(color: const Color(0xFFFECACA)),
    borderRadius: BorderRadius.circular(12),
  ),
  child: Text(
    'Reason: $text',
    style: _t(12, color: const Color(0xFF991B1B), height: 1.4),
  ),
);

/// The three steps every request goes through.
Widget _progress(String status, String when, String done) => timeline([
  timelineStep(
    state: 'complete',
    title: 'Submitted',
    time: when,
    body: const TextSpan(text: 'Received by the Maatram team.'),
  ),
  if (status == 'pending')
    timelineStep(
      state: 'review',
      title: 'Under review',
      time: 'In progress',
      body: const TextSpan(text: 'An admin is checking it.'),
    ),
  if (status == 'rejected')
    timelineStep(
      state: 'rejected',
      title: 'Rejected',
      time: '',
      body: const TextSpan(text: 'See the reason above.'),
    )
  else
    timelineStep(
      state: status == 'approved' ? 'complete' : 'pending',
      number: '3',
      title: 'Approved',
      time: '',
      body: TextSpan(text: done),
    ),
]);

/// Returns true when the volunteer wants to send a new proof.
Future<bool?> showProofStatus(
  BuildContext context,
  Json proof,
  String eventName,
) => showAssignedModal<bool>(
  context,
  label: 'Proof Submission',
  builder: (ctx) => _sheet(
    icon: 'Camera',
    title: 'Proof Submission',
    sub: '$eventName · ${proof['id']}',
    body: [
      if (proof['status'] == 'rejected') _reason('${proof['reason']}'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final ph in jsonList(proof['photos']))
            GestureDetector(
              onTap: () => showPrivatePhoto(
                ctx,
                'proofs',
                '${ph['path']}',
                '${ph['place'] ?? 'Proof photo'}',
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: PrivateImage(
                  'proofs',
                  '${ph['path']}',
                  width: 120,
                  height: 90,
                  label: 'Proof photo',
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 16),
      _progress(
        '${proof['status']}',
        '${proof['submittedAt']}',
        'Your hours are credited.',
      ),
    ],
    foot: [
      ModalBtn(label: 'Close', onTap: () => Navigator.of(ctx).pop(false)),
      const Spacer(),
      if (proof['status'] == 'rejected')
        ModalBtn(
          label: 'Resubmit Proof',
          primary: true,
          leading: 'Camera',
          onTap: () => Navigator.of(ctx).pop(true),
        ),
    ],
  ),
);

/// Returns true when the volunteer wants to raise another request.
Future<bool?> showFundStatus(
  BuildContext context,
  Json fund,
  String eventName,
) => showAssignedModal<bool>(
  context,
  label: 'Funding Request Details',
  builder: (ctx) => _sheet(
    icon: 'Wallet',
    title: 'Funding Request Details',
    sub: '$eventName · ${fund['id']}',
    body: [
      if (fund['status'] == 'rejected') _reason('${fund['reason']}'),
      Text('₹ ${fund['amount']}', style: _t(24, weight: FontWeight.w800)),
      const SizedBox(height: 6),
      _fact('Title', '${fund['title']}'),
      _fact('Category', '${fund['category']}'),
      _fact('Payment mode', '${fund['payment']}'),
      _fact('Purpose', '${fund['description']}'),
      const SizedBox(height: 10),
      _progress(
        '${fund['status']}',
        '${fund['submittedAt']}',
        'The Maatram team sends the amount to your account.',
      ),
    ],
    foot: [
      ModalBtn(label: 'Close', onTap: () => Navigator.of(ctx).pop(false)),
      const Spacer(),
      ModalBtn(
        label: 'New Fund Request',
        primary: true,
        leading: 'Plus',
        onTap: () => Navigator.of(ctx).pop(true),
      ),
    ],
  ),
);

Future<void> showThankNote(BuildContext context, Json note, String eventName) =>
    showAssignedModal<void>(
      context,
      label: 'Thank You Note',
      builder: (ctx) => _ThankNote(note: note, eventName: eventName),
    );

class _ThankNote extends StatelessWidget {
  const _ThankNote({required this.note, required this.eventName});
  final Json note;
  final String eventName;

  @override
  Widget build(BuildContext context) {
    final me = MockData.I.student;
    final text =
        'Dear ${me['name']},\n\nOn behalf of the entire Maatram Foundation team, we express our heartfelt gratitude for your dedicated volunteering at $eventName. Your proactive service, teamwork, and positive energy made a real impact. You truly embody the spirit of giving back!';
    return _sheet(
      icon: 'Award',
      title: 'Thank You Note',
      sub: '$eventName · ${note['code']}',
      body: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFBEB),
            border: Border.all(color: const Color(0xFFFDE68A)),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              Image.asset(
                'assets/public/brand/maatram-foundation-logo.png',
                height: 52,
                semanticLabel: 'Maatram Foundation',
              ),
              const SizedBox(height: 12),
              Text(text, style: _t(12.5, height: 1.5)),
              const SizedBox(height: 12),
              Text(
                'Maatram Foundation · ${note['code']}',
                style: _t(10, color: MqColors.muted),
              ),
            ],
          ),
        ),
      ],
      foot: [
        ModalBtn(label: 'Close', onTap: () => Navigator.of(context).pop()),
        const Spacer(),
        ModalBtn(
          label: 'Copy Note',
          primary: true,
          leading: 'FileText',
          onTap: () async {
            await Clipboard.setData(
              ClipboardData(text: '$text\n\n${note['code']}'),
            );
            if (context.mounted) showMessage(context, 'Thank you note copied.');
          },
        ),
      ],
    );
  }
}

/// Files picked from the device, with their contents.
Future<List<(String, Uint8List)>> pickFilesWithBytes({
  FileType type = FileType.any,
  List<String>? extensions,
}) async {
  final picked = await FilePicker.pickFiles(
    type: extensions == null ? type : FileType.custom,
    allowedExtensions: extensions,
  );
  return [for (final f in picked) (f.name, await f.xFile.readAsBytes())];
}
