import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/assets.dart';
import '../../core/backend/live.dart';
import '../../core/data/mock_data.dart';
import '../../core/routing/nav.dart';
import '../../core/state/maatram_state.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/responsive.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/mq.dart';

/// Port of `routes/verified.tsx`.
class VerifiedScreen extends StatelessWidget {
  const VerifiedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = MockData.I.student;
    final role = context.read<SessionStore>().get('maatram-role') ?? 'student';
    final category = role == 'alumni' && !Live.on
        ? 'Alumni'
        : s['category'] as String;
    final pinfoFs = vw(context, 2.6, 9.5, 12);

    Widget pinfo(String icon, Widget text) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 18,
            child: Lucide(icon, size: 15, color: MqColors.text),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: DefaultTextStyle(
              style: mqText(size: pinfoFs, height: 1.3, color: MqColors.text),
              child: text,
            ),
          ),
        ],
      ),
    );

    return MqScreen(
      deco: Deco.tl,
      footer: Footer.building,
      children: [
        const SizedBox(height: 26),
        const Logo(),
        // .mq-check with strokes either side
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 4),
          child: Center(
            child: SizedBox(
              width: 58,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Image.asset(
                    a('illustrations/success-checkmark.png'),
                    width: 58,
                    semanticLabel: 'Success',
                  ),
                  Positioned(
                    left: -50,
                    top: 4,
                    width: 36,
                    child: Transform.flip(
                      flipX: true,
                      child: Image.asset(
                        a('decorations/yellow-emphasis-strokes.png'),
                      ),
                    ),
                  ),
                  Positioned(
                    right: -50,
                    top: 4,
                    width: 36,
                    child: Image.asset(
                      a('decorations/yellow-emphasis-strokes.png'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const MqTitle(['Login ', HlText('Successful!')], italic: true),
        const MqSub(
          'Your Maatram ID has been verified and your profile has been fetched successfully.',
          maxWidthCh: 30,
        ),
        // .mq-profile
        Container(
          margin: const EdgeInsets.only(top: 14),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFF2EFE6)),
            boxShadow: [
              cssShadow(0, 8, 20, rgba(0, 0, 0, 0.08)),
              const BoxShadow(offset: Offset(-4, -4), color: MqColors.yellow),
              const BoxShadow(offset: Offset(4, 4), color: MqColors.yellow),
            ],
          ),
          child: LayoutBuilder(
            builder: (context, c) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: c.maxWidth * 0.38,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [cssShadow(0, 4, 12, rgba(0, 0, 0, 0.1))],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: AspectRatio(
                        aspectRatio: 300 / 348,
                        child: Image.asset(
                          a(
                            Live.on
                                ? 'dashboard/avatar-generic.png'
                                : 'photos/student-portrait.jpg',
                          ),
                          fit: BoxFit.cover,
                          semanticLabel: s['name'] as String,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 4, bottom: 6),
                          child: Text(
                            s['name'] as String,
                            style: mqText(
                              size: vw(context, 5, 18, 24),
                              weight: FontWeight.w800,
                              letterSpacingEm: -0.03,
                              color: MqColors.text,
                              height: 1.2,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: const LinearGradient(
                              colors: [Color(0xFFFFF4C4), Color(0xFFFFE88A)],
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text.rich(
                                  TextSpan(
                                    children: [
                                      const TextSpan(text: 'Maatram ID: '),
                                      TextSpan(
                                        text: s['maatramId'] as String,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                  style: mqText(
                                    size: vw(context, 2.8, 10, 13),
                                    color: MqColors.text,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Lucide(
                                'QrCode',
                                size: 16,
                                color: MqColors.text,
                              ),
                            ],
                          ),
                        ),
                        pinfo('GraduationCap', Text(category)),
                        pinfo('Landmark', Text(s['college'] as String)),
                        if ('${s['department']}'.isNotEmpty)
                          pinfo(
                            'BookOpen',
                            Text(
                              '${s['department']}'
                              '${'${s['academicPeriod']}'.isEmpty ? '' : '\n(${s['academicPeriod']})'}',
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        // .mq-triple
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: cssGradient(135, const [
              Color(0xFFFFFCF4),
              Color(0xFFFFF5DD),
            ]),
            border: Border.all(color: const Color(0xFFF5EBD0)),
            boxShadow: [cssShadow(0, 4, 10, rgba(0, 0, 0, 0.05))],
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if ('${s['year']}'.isNotEmpty)
                  _TripleCell(icon: 'CalendarDays', value: s['year'] as String)
                else
                  _TripleCell(
                    icon: 'Clock3',
                    label: 'Volunteer Hours',
                    value: '${MockData.I.dashboard['volunteerHours']}',
                  ),
                const VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: Color(0xFFCFCAB9),
                ),
                _TripleCell(
                  icon: 'MapPin',
                  label: 'Native Location',
                  value: s['nativeLocation'] as String,
                ),
                const VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: Color(0xFFCFCAB9),
                ),
                _TripleCell(
                  icon: 'Building2',
                  label: 'College Location',
                  value: s['collegeLocation'] as String,
                ),
              ],
            ),
          ),
        ),
        LayoutBuilder(
          builder: (context, c) {
            final m = c.maxWidth * 0.08;
            return Padding(
              padding: EdgeInsets.fromLTRB(m, 22, m, 6),
              child: PrimaryButton(
                label: 'Continue to Dashboard',
                onPressed: () {
                  context.read<SessionStore>().armDashboardEntrance();
                  navTo(context, '/dashboard');
                },
              ),
            );
          },
        ),
      ],
    );
  }
}

class _TripleCell extends StatelessWidget {
  const _TripleCell({required this.icon, required this.value, this.label});
  final String icon;
  final String value;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Lucide(icon, size: 17, color: MqColors.text),
          const SizedBox(height: 2),
          if (label != null) ...[
            Text(
              label!,
              textAlign: TextAlign.center,
              style: mqText(
                size: vw(context, 2.2, 8, 11),
                color: MqColors.text,
              ),
            ),
            const SizedBox(height: 2),
          ],
          Text(
            value,
            textAlign: TextAlign.center,
            style: mqText(
              size: vw(context, 3.2, 11.5, 15),
              weight: FontWeight.w800,
              color: MqColors.text,
            ),
          ),
        ],
      ),
    );
  }
}
