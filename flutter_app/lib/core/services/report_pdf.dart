import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../backend/live.dart';
import '../data/mock_data.dart';
import '../../features/impact/impact_screen.dart' show formatEnIn;

/// Port of `src/lib/report-pdf.ts` — the 8-page A4 "Report Analytics" PDF.
/// Drawn with low-level [PdfGraphics] using the same coordinates as the
/// pdf-lib original (top-based `y` values are flipped via [_ph]).

const reportPeriods = ['This Month', 'Last 3 Months', 'This Year'];

const double _pw = 595.28, _ph = 841.89;
const _navy = PdfColor(0.043, 0.106, 0.239);
const _ink = PdfColor(0.11, 0.12, 0.15);
const _yellow = PdfColor(1, 0.788, 0);
const _yellowSoft = PdfColor(1, 0.949, 0.804);
const _cream = PdfColor(1, 0.976, 0.929);
const _areaFill = PdfColor(1, 0.96, 0.86);
const _muted = PdfColor(0.42, 0.45, 0.52);
const _border = PdfColor(0.906, 0.91, 0.929);
const _grid = PdfColor(0.933, 0.941, 0.957);
const _creamBorder = PdfColor(0.96, 0.9, 0.68);
const _green = PdfColor(0.086, 0.463, 0.106);
const _white = PdfColor(1, 1, 1);

String _fmt(num n) => formatEnIn(n);
String _rupee(num n) => '₹${_fmt(n)}';

class _Period {
  _Period(
    this.title,
    this.sub,
    this.range,
    this.note,
    this.series,
    this.events,
    this.funded, [
    this.volunteers = 4500,
  ]);
  final String title, sub, range, note;
  final List<(String, int)> series;
  final int events, funded;
  final int volunteers;
}

/// Totals over the whole student list.
Json get _counts => MockData.I.volunteers['volunteerCounts'] as Json;

_Period _periodInfo(String p, Json a) {
  final months = jsonList(
    a['monthlyContribution'],
  ).map((m) => (m['label'] as String, (m['value'] as num).toInt())).toList();
  final ev = (a['monthlyEvents'] as List)
      .map((e) => (e as num).toInt())
      .toList();
  final fu = (a['monthlyFunded'] as List)
      .map((e) => (e as num).toInt())
      .toList();
  int sum(Iterable<int> l) => l.fold(0, (x, y) => x + y);
  List<T> last<T>(List<T> l, int n) => l.sublist(l.length - n);
  if (Live.on) {
    // The lists hold the last 12 months, ending with this one.
    final now = DateTime.now();
    final n = switch (p) {
      'This Month' => 1,
      'Last 3 Months' => 3,
      _ => now.month,
    };
    final from = DateTime(now.year, now.month - n + 1);
    String short(int m) => _monthNames[m - 1].substring(0, 3);
    final span = n == 1
        ? '${_monthNames[now.month - 1]} ${now.year}'
        : '${_monthNames[from.month - 1]}${from.year == now.year ? '' : ' ${from.year}'} – ${_monthNames[now.month - 1]} ${now.year}';
    final series = last(months, math.max(n, n == 1 ? 5 : n));
    return _Period(
      p,
      span,
      '${short(from.month)} 1, ${from.year} – ${short(now.month)} ${now.day}, ${now.year}',
      'Volunteer hours recorded in the app, ${series.first.$1} – ${series.last.$1}',
      series,
      sum(last(ev, n)),
      sum(last(fu, n)),
      (_counts['all'] as num).toInt(),
    );
  }
  return switch (p) {
    'This Month' => _Period(
      'This Month',
      'November 2026',
      'Nov 1 – Nov 30, 2026',
      'Volunteer hours contributed July – November 2026',
      last(months, 5),
      ev[10],
      fu[10],
    ),
    'Last 3 Months' => _Period(
      'Last 3 Months',
      'September – November 2026',
      'Sep 1 – Nov 30, 2026',
      'Volunteer hours contributed September – November 2026',
      last(months, 3),
      sum(last(ev, 3)),
      sum(last(fu, 3)),
    ),
    _ => _Period(
      'This Year',
      'January – November 2026',
      'Jan 1 – Nov 30, 2026',
      'Volunteer hours contributed January – November 2026',
      months,
      sum(ev),
      sum(fu),
    ),
  };
}

PdfColor _hex(String h) =>
    PdfColor.fromInt(0xFF000000 | int.parse(h.substring(1), radix: 16));

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

class _Pen {
  _Pen(this.g, this.font, this.bold);
  final PdfGraphics g;
  final PdfFont font, bold;

  double width(String s, PdfFont f, double size) =>
      f.stringMetrics(s).advanceWidth * size;

  /// `T()` — text at a top-based baseline.
  void t(
    String s,
    double x,
    double y,
    double size, {
    bool b = false,
    PdfColor color = _ink,
    String align = 'left',
  }) {
    final f = b ? bold : font;
    final w = width(s, f, size);
    final dx = align == 'center' ? x - w / 2 : (align == 'right' ? x - w : x);
    g
      ..setFillColor(color)
      ..drawString(f, size, s, dx, _ph - y);
  }

  String fit(String s, PdfFont f, double size, double maxW) {
    if (width(s, f, size) <= maxW) return s;
    var out = s;
    while (out.length > 1 && width('$out…', f, size) > maxW) {
      out = out.substring(0, out.length - 1);
    }
    return '$out…';
  }

  List<String> wrap(String s, double size, double maxW) {
    final lines = <String>[];
    var cur = '';
    for (final w in s.split(' ')) {
      final t = cur.isEmpty ? w : '$cur $w';
      if (width(t, font, size) > maxW && cur.isNotEmpty) {
        lines.add(cur);
        cur = w;
      } else {
        cur = t;
      }
    }
    if (cur.isNotEmpty) lines.add(cur);
    return lines;
  }

  /// Plain rectangle in pdf-lib coordinates (bottom-left origin).
  void rect(double x, double y, double w, double h, PdfColor c) => g
    ..setFillColor(c)
    ..drawRect(x, y, w, h)
    ..fillPath();

  /// Rounded rect whose TOP-LEFT is at top-based (x, yTop).
  void roundRect(
    double x,
    double yTop,
    double w,
    double h,
    double r, {
    PdfColor? fill,
    PdfColor? border,
    double bw = 1,
  }) {
    if (fill != null) {
      g
        ..setFillColor(fill)
        ..drawRRect(x, _ph - yTop - h, w, h, r, r)
        ..fillPath();
    }
    if (border != null) {
      g
        ..setStrokeColor(border)
        ..setLineWidth(bw)
        ..drawRRect(x, _ph - yTop - h, w, h, r, r)
        ..strokePath();
    }
  }

  void line(
    double x1,
    double y1,
    double x2,
    double y2,
    double th,
    PdfColor c,
  ) => g
    ..setStrokeColor(c)
    ..setLineWidth(th)
    ..moveTo(x1, y1)
    ..lineTo(x2, y2)
    ..strokePath();

  void circle(
    double x,
    double y,
    double r, {
    PdfColor? fill,
    PdfColor? border,
    double bw = 1,
  }) {
    if (fill != null) {
      g
        ..setFillColor(fill)
        ..drawEllipse(x, y, r, r)
        ..fillPath();
    }
    if (border != null) {
      g
        ..setStrokeColor(border)
        ..setLineWidth(bw)
        ..drawEllipse(x, y, r, r)
        ..strokePath();
    }
  }
}

class ReportPdf {
  static String fileName(String period) =>
      'Maatram-Report-Analytics-${period.toLowerCase().replaceAll(RegExp(r'\s+'), '-')}.pdf';

  static Future<Uint8List> build(
    String period, {
    AssetBundle? bundle,
    DateTime? now,
  }) async {
    final b = bundle ?? rootBundle;
    final a = MockData.I.admin;
    final doc = PdfDocument();
    final font = PdfTtfFont(
      doc,
      await b.load('assets/src/fonts/dejavu-sans.ttf'),
    );
    final bold = PdfTtfFont(
      doc,
      await b.load('assets/src/fonts/dejavu-sans-bold.ttf'),
    );
    final logoBytes = (await b.load(
      'assets/src/admin/maatram-logo-full.png',
    )).buffer.asUint8List();
    final logo = PdfImage.file(doc, bytes: logoBytes);
    final p = _periodInfo(period, a);
    final d = now ?? DateTime.now();
    final genDate = '${d.day} ${_monthNames[d.month - 1]} ${d.year}';
    const total = 8;
    final top30 = jsonList(a['topContributors30']);
    final top30Hours = top30.fold<int>(
      0,
      (s, t) => s + (t['hours'] as num).toInt(),
    );

    _Pen page() => _Pen(
      PdfPage(doc, pageFormat: const PdfPageFormat(_pw, _ph)).getGraphics(),
      font,
      bold,
    );

    void header(_Pen c) {
      const lw = 34.0;
      final lh = logo.height / logo.width * lw;
      c.g.drawImage(logo, 40, _ph - 54, lw, lh);
      c.t('Maatram Foundation', 78, 24, 12, b: true, color: _navy);
      c.t('Report Analytics', 78, 38, 8.5, color: _muted);
      c.t(
        '${p.title} • ${p.sub}',
        _pw - 40,
        24,
        9,
        b: true,
        color: _navy,
        align: 'right',
      );
      c.t(
        'Generated on $genDate',
        _pw - 40,
        38,
        8,
        color: _muted,
        align: 'right',
      );
      c.rect(40, _ph - 48, _pw - 80, 1.5, _yellow);
    }

    void footer(_Pen c, int n) {
      c.line(40, 52, _pw - 40, 52, 0.7, _border);
      c.t(
        'Maatram Foundation — Report Analytics',
        40,
        _ph - 36,
        7.5,
        color: _muted,
      );
      c.t(
        'Page $n of $total',
        _pw - 40,
        _ph - 36,
        7.5,
        color: _muted,
        align: 'right',
      );
    }

    void sectionTitle(_Pen c, String title, String? sub, double yTop) {
      c.rect(40, _ph - yTop - 18, 5, 18, _yellow);
      c.t(title, 54, yTop + 13, 15, b: true, color: _navy);
      if (sub != null) c.t(sub, 54, yTop + 30, 9.5, b: true, color: _muted);
    }

    double table(
      _Pen c, {
      required double x,
      required double yTop,
      required List<double> cols,
      required List<String> headers,
      required List<List<String>> rows,
      required double rowH,
      double size = 9,
      required List<String> align,
      List<String>? totalRow,
    }) {
      final w = cols.fold<double>(0, (s, v) => s + v);
      final xs = <double>[x];
      for (final cw in cols.sublist(0, cols.length - 1)) {
        xs.add(xs.last + cw);
      }
      const pad = 8.0;
      double anchor(int i) => align[i] == 'left'
          ? xs[i] + pad
          : (align[i] == 'right' ? xs[i] + cols[i] - pad : xs[i] + cols[i] / 2);
      c.rect(x, _ph - yTop - 22, w, 22, _yellow);
      for (var i = 0; i < headers.length; i++) {
        c.t(
          headers[i],
          anchor(i),
          yTop + 15,
          size,
          b: true,
          color: _navy,
          align: align[i],
        );
      }
      var y = yTop + 22;
      for (var ri = 0; ri < rows.length; ri++) {
        if (ri.isOdd) c.rect(x, _ph - y - rowH, w, rowH, _cream);
        final base = y + rowH / 2 + size * 0.36;
        final row = rows[ri];
        for (var ci = 0; ci < row.length; ci++) {
          c.t(
            c.fit(row[ci], font, size, cols[ci] - pad * 2),
            anchor(ci),
            base,
            size,
            color: ci == row.length - 1 && align[ci] == 'right' ? _navy : _ink,
            align: align[ci],
          );
        }
        c.line(x, _ph - y - rowH, x + w, _ph - y - rowH, 0.5, _border);
        y += rowH;
      }
      if (totalRow != null) {
        c.rect(x, _ph - y - 20, w, 20, _yellowSoft);
        for (var ci = 0; ci < totalRow.length; ci++) {
          if (totalRow[ci].isNotEmpty) {
            c.t(
              totalRow[ci],
              anchor(ci),
              y + 13,
              size,
              b: true,
              color: _navy,
              align: align[ci],
            );
          }
        }
        y += 20;
      }
      c.rect(x, _ph - y - 0.5, w, 0.5, _border);
      return y;
    }

    // ===== 1 · Cover =====
    {
      final c = page();
      c.rect(0, _ph - 10, _pw, 10, _yellow);
      // SVG waves anchored at y=150 / y=140 (y-down local coords → flip).
      void wave(double oy, List<double> pts, double bottom, PdfColor col) {
        double fy(double v) => oy - v;
        c.g
          ..setFillColor(col)
          ..moveTo(0, fy(pts[0]))
          ..curveTo(pts[1], fy(pts[2]), pts[3], fy(pts[4]), pts[5], fy(pts[6]))
          ..curveTo(
            pts[7],
            fy(pts[8]),
            pts[9],
            fy(pts[10]),
            pts[11],
            fy(pts[12]),
          )
          ..lineTo(_pw, fy(bottom))
          ..lineTo(0, fy(bottom))
          ..closePath()
          ..fillPath();
      }

      wave(
        150,
        [52, 110, 4, 230, 92, 330, 48, 430, 8, 520, 62, _pw, 30],
        150,
        _yellowSoft,
      );
      wave(
        140,
        [70, 120, 20, 240, 104, 350, 58, 450, 18, 530, 74, _pw, 44],
        140,
        _yellow,
      );
      const lw = 96.0;
      final lh = logo.height / logo.width * lw;
      c.g.drawImage(logo, (_pw - lw) / 2, _ph - 210, lw, lh);
      c.t(
        'Report Analytics',
        _pw / 2,
        290,
        34,
        b: true,
        color: _navy,
        align: 'center',
      );
      c.t(
        'Maatram Foundation • Volunteering & Community Impact',
        _pw / 2,
        316,
        11,
        color: _muted,
        align: 'center',
      );
      c.roundRect(_pw / 2 - 130, 360, 260, 36, 18, fill: _yellow);
      c.t(
        '${p.title} — ${p.sub}',
        _pw / 2,
        383,
        12,
        b: true,
        color: _navy,
        align: 'center',
      );
      c.t('Reporting period: ${p.range}', _pw / 2, 420, 10, align: 'center');
      c.t(
        'Generated on $genDate • Maatram Admin Dashboard',
        _pw / 2,
        438,
        9,
        color: _muted,
        align: 'center',
      );
      final stats = [
        ('Total Volunteers', _fmt(p.volunteers)),
        ('Events Completed', _fmt(p.events)),
        ('Funded Amount', _rupee(p.funded)),
      ];
      for (final (i, (label, value)) in stats.indexed) {
        final x = 55.0 + i * 170;
        c.roundRect(x, 500, 150, 86, 14, fill: _white, border: _border);
        c.rect(x + 14, _ph - 516, 34, 5, _yellow);
        c.t(value, x + 75, 556, 19, b: true, color: _navy, align: 'center');
        c.t(label, x + 75, 574, 9, color: _muted, align: 'center');
      }
      c.t(
        'Prepared for the Maatram Foundation administration team.',
        _pw / 2,
        660,
        9,
        color: _muted,
        align: 'center',
      );
    }

    // ===== 2 · Impact Overview =====
    {
      final c = page();
      header(c);
      sectionTitle(
        c,
        'Impact Overview',
        'Key volunteering numbers — ${p.title}, ${p.sub}',
        90,
      );
      final stats = a['adminStats'] as Json;
      final cards = [
        (
          'V',
          _fmt(p.volunteers),
          'Total Volunteers',
          Live.on ? '${stats['newVolunteersWeek']} joined this week' : '+18%',
        ),
        ('E', _fmt(p.events), 'Events Completed', Live.on ? '' : '+12%'),
        (
          'C',
          Live.on ? '${stats['activeEvents']}' : '12',
          'Current Events',
          Live.on
              ? '${stats['newEventsWeek']} added this week'
              : '+3 this week',
        ),
        ('₹', _rupee(p.funded), 'Funded Amount', Live.on ? '' : '+27%'),
      ];
      for (final (i, (glyph, value, label, delta)) in cards.indexed) {
        final x = 40.0 + (i % 2) * 262, yTop = 128.0 + (i ~/ 2) * 118;
        c.roundRect(x, yTop, 253, 104, 16, fill: _white, border: _border);
        c.circle(x + 34, _ph - yTop - 52, 18, fill: _yellowSoft);
        c.t(
          glyph,
          x + 34,
          yTop + 57,
          14,
          b: true,
          color: _navy,
          align: 'center',
        );
        c.t(value, x + 62, yTop + 44, 20, b: true, color: _navy);
        c.t(label, x + 62, yTop + 62, 9.5, color: _muted);
        if (delta.isNotEmpty) {
          c.t('▲ $delta', x + 62, yTop + 82, 9, b: true, color: _green);
        }
      }
      c.roundRect(40, 380, 515, 132, 16, fill: _cream, border: _creamBorder);
      c.t('${p.title}’s Insight', 60, 408, 12, b: true, color: _navy);
      final insight = Live.on
          ? '${_fmt(p.events)} events were completed and ${_rupee(p.funded)} was approved for volunteer expenses in this period. The student list has ${_fmt(p.volunteers)} people across ${_counts['colleges']} colleges, and ${_fmt(_counts['volunteered'] as num)} of them have recorded service. The top 30 students together have ${_fmt(top30Hours)} hours of community service.'
          : 'Volunteer participation increased by 18% compared to the previous period. A total of ${_fmt(p.events)} events were completed, engaging ${_fmt(p.volunteers)} volunteers across 10 partner colleges. ${_rupee(p.funded)} was funded to support volunteer contributions, and the top 30 volunteers together logged ${_fmt(top30Hours)} hours of community service.';
      for (final (i, l) in c.wrap(insight, 9.5, 475).indexed) {
        c.t(l, 60, 430.0 + i * 14, 9.5);
      }
      c.t('Period: ${p.range}', 60, 494, 8.5, b: true, color: _muted);
      footer(c, 2);
    }

    // ===== 3 · Volunteers Contribution (line chart) =====
    {
      final c = page();
      header(c);
      sectionTitle(c, 'Volunteers Contribution', p.note, 90);
      const cx = 40.0, cy = 128.0, cw = 515.0, ch = 392.0;
      c.roundRect(cx, cy, cw, ch, 16, fill: _white, border: _border);
      const l = 56.0, r = cw - 20, tm = 44.0, bm = ch - 66;
      final maxV = p.series.map((s) => s.$2).reduce(math.max);
      final unit = maxV > 500 ? 250 : (maxV > 50 ? 50 : 10);
      final top = math.max(1, (maxV / unit).ceil()) * unit;
      final step = (r - l) / math.max(p.series.length - 1, 1);
      (double, double) pt(int i, num v) =>
          (l + i * step, tm + (bm - tm) * (1 - v / top));
      (double, double) l2p(double lx, double ly) => (cx + lx, _ph - cy - ly);
      for (var gi = 0; gi <= 5; gi++) {
        final v = top / 5 * gi;
        final gy = pt(0, v).$2;
        final s = l2p(l, gy), e = l2p(r, gy);
        c.line(s.$1, s.$2, e.$1, e.$2, 0.7, gi == 0 ? _border : _grid);
        c.t(
          _fmt(v.round()),
          cx + l - 8,
          cy + gy + 3.5,
          8,
          color: _muted,
          align: 'right',
        );
      }
      final pts = [for (final (i, s) in p.series.indexed) pt(i, s.$2)];
      // area
      c.g.setFillColor(_areaFill);
      for (final (i, q) in pts.indexed) {
        final m = l2p(q.$1, q.$2);
        i == 0 ? c.g.moveTo(m.$1, m.$2) : c.g.lineTo(m.$1, m.$2);
      }
      final br = l2p(pts.last.$1, bm), bl = l2p(pts.first.$1, bm);
      c.g
        ..lineTo(br.$1, br.$2)
        ..lineTo(bl.$1, bl.$2)
        ..closePath()
        ..fillPath();
      // line
      c.g
        ..setStrokeColor(_yellow)
        ..setLineWidth(3);
      for (final (i, q) in pts.indexed) {
        final m = l2p(q.$1, q.$2);
        i == 0 ? c.g.moveTo(m.$1, m.$2) : c.g.lineTo(m.$1, m.$2);
      }
      c.g.strokePath();
      for (final (i, q) in pts.indexed) {
        final m = l2p(q.$1, q.$2);
        c.circle(m.$1, m.$2, 4, fill: _white, border: _yellow, bw: 2.5);
        final isLast = i == pts.length - 1;
        const pillW = 46.0;
        c.roundRect(
          cx + q.$1 - pillW / 2,
          cy + q.$2 - 30,
          pillW,
          18,
          9,
          fill: isLast ? _yellow : _white,
          border: isLast ? null : _border,
        );
        c.t(
          _fmt(p.series[i].$2),
          cx + q.$1,
          cy + q.$2 - 16.5,
          8.5,
          b: isLast,
          align: 'center',
        );
        c.t(
          p.series[i].$1,
          cx + q.$1,
          cy + ch - 52,
          9,
          b: isLast,
          color: isLast ? _ink : _muted,
          align: 'center',
        );
      }
      final vals = p.series.map((s) => s.$2).toList();
      final first = vals.first, lastV = vals.last;
      final avg = (vals.fold<int>(0, (s, v) => s + v) / vals.length).round();
      final growth = first == 0
          ? null
          : ((lastV - first) / first * 100).round();
      final facts = [
        'Peak: ${p.series[vals.indexOf(maxV)].$1} — ${_fmt(maxV)} hrs',
        growth == null
            ? 'Growth: no hours in ${p.series.first.$1}'
            : 'Growth: ${growth < 0 ? '' : '+'}$growth% since ${p.series.first.$1}',
        'Average: ${_fmt(avg)} hrs / month',
      ];
      c.roundRect(40, 534, 515, 56, 14, fill: _yellowSoft);
      for (final (i, f) in facts.indexed) {
        c.t(f, 62.0 + i * 168, 566, 9.5, b: true, color: _navy);
      }
      footer(c, 3);
    }

    // ===== 4 · Contribution Distribution (pie) =====
    {
      final c = page();
      header(c);
      sectionTitle(
        c,
        'Contribution Distribution',
        'Share of volunteer hours by activity type — ${p.title}',
        90,
      );
      c.roundRect(40, 122, 515, 268, 16, fill: _white, border: _border);
      final cats = jsonList(a['contributionCategories']);
      final totalShare = cats.fold<num>(0, (s, x) => s + (x['share'] as num));
      const pcx = 165.0, pcy = 256.0, pr = 96.0;
      var angle = 90.0;
      for (final cat in cats) {
        final sweep = (cat['share'] as num) / math.max(1, totalShare) * 360;
        c.g
          ..setFillColor(_hex(cat['color'] as String))
          ..moveTo(pcx, _ph - pcy);
        for (var s = 0; s <= 24; s++) {
          final th = (angle - sweep * s / 24) * math.pi / 180;
          c.g.lineTo(pcx + pr * math.cos(th), _ph - pcy + pr * math.sin(th));
        }
        c.g
          ..closePath()
          ..fillPath();
        angle -= sweep;
      }
      c.circle(pcx, _ph - pcy, pr * 0.42, fill: _white);
      c.t('100%', pcx, pcy + 3, 10, color: _navy, align: 'center');
      for (final (i, cat) in cats.indexed) {
        final y = 172.0 + i * 42;
        c.rect(330, _ph - y - 14, 14, 14, _hex(cat['color'] as String));
        c.t(cat['name'] as String, 354, y, 10, b: true);
        c.t('${cat['share']}% of hours', 354, y + 14, 9, color: _muted);
      }
      for (final (i, (label, value)) in [
        (
          'Avg hrs / volunteer',
          Live.on
              ? ((_counts['hours'] as num) /
                        math.max(1, _counts['volunteered'] as num))
                    .toStringAsFixed(1)
              : '7.8',
        ),
        (
          'Participation rate',
          Live.on
              ? '${((_counts['volunteered'] as num) / math.max(1, _counts['all'] as num) * 100).round()}%'
              : '86%',
        ),
        (
          Live.on ? 'Have volunteered' : 'Active volunteers',
          Live.on ? _fmt(_counts['volunteered'] as num) : '3,870',
        ),
      ].indexed) {
        final x = 40.0 + i * 178;
        c.roundRect(x, 428, 160, 78, 14, fill: _white, border: _border);
        c.rect(x + 14, _ph - 442, 30, 4, _yellow);
        c.t(value, x + 80, 470, 18, b: true, color: _navy, align: 'center');
        c.t(label, x + 80, 488, 9, color: _muted, align: 'center');
      }
      c.roundRect(40, 528, 515, 62, 14, fill: _cream, border: _creamBorder);
      c.t('What this tells us', 60, 552, 10.5, b: true, color: _navy);
      for (final (i, l)
          in c
              .wrap(
                Live.on
                    ? (cats.first['share'] == 100 && cats.length == 1
                          ? 'All hours recorded in the app so far fall under: ${cats.first['name']}. The split becomes clearer as more events finish.'
                          : '${cats.first['name']} leads with ${cats.first['share']}% of the volunteer hours recorded in the app.')
                    : 'Environment and Education activities drive nearly two-thirds of all volunteer hours, showing a strong service orientation among student volunteers.',
                9,
                470,
              )
              .indexed) {
        c.t(l, 60, 570.0 + i * 13, 9);
      }
      footer(c, 4);
    }

    // ===== 5 · Top Contributed Volunteers =====
    {
      final c = page();
      header(c);
      sectionTitle(
        c,
        'Top Contributed Volunteers',
        'Top 30 student volunteers by hours — ${p.title}, ${p.sub}',
        90,
      );
      table(
        c,
        x: 40,
        yTop: 128,
        cols: [38, 190, 216, 71],
        headers: ['#', 'Volunteer', 'College • Year', 'Hours'],
        align: ['center', 'left', 'left', 'right'],
        rows: [
          for (final t in top30)
            [
              '${t['rank']}',
              t['name'] as String,
              '${t['college']} • ${t['year']}',
              '${_fmt(t['hours'] as num)} hrs',
            ],
        ],
        rowH: 17,
        size: 8.5,
        totalRow: [
          '',
          'Total — Top 30 Contributors',
          '',
          '${_fmt(top30Hours)} hrs',
        ],
      );
      c.t(
        'College and year are shown alongside every volunteer so co-ordinators can spot strong campuses at a glance.',
        40,
        700,
        8,
        color: _muted,
      );
      footer(c, 5);
    }

    // ===== 6 · Top Performing Alumni =====
    {
      final c = page();
      header(c);
      sectionTitle(
        c,
        'Top Performing Alumni',
        'Alumni contributors and mentors — ${p.title}, ${p.sub}',
        90,
      );
      final board = jsonList(a['alumniBoard']);
      final events = board.fold<int>(
        0,
        (s, t) => s + (t['eventsLed'] as num).toInt(),
      );
      final hours = board.fold<int>(
        0,
        (s, t) => s + (t['hours'] as num).toInt(),
      );
      table(
        c,
        x: 40,
        yTop: 128,
        cols: [36, 132, 62, 78, 92, 115],
        headers: [
          '#',
          'Alumni',
          'Batch',
          'Events Led',
          'Total Hours',
          'Recognition',
        ],
        align: ['center', 'left', 'center', 'center', 'right', 'left'],
        rows: [
          for (final t in board)
            [
              '${t['rank']}',
              t['name'] as String,
              t['batch'] as String,
              '${t['eventsLed']}',
              '${_fmt(t['hours'] as num)} hrs',
              t['badge'] as String,
            ],
        ],
        rowH: 26,
        totalRow: [
          '',
          'Total — Top 10 Alumni',
          '',
          '$events',
          '${_fmt(hours)} hrs',
          '',
        ],
      );
      c.roundRect(40, 470, 515, 56, 14, fill: _yellowSoft);
      for (final (i, l)
          in c
              .wrap(
                'Alumni ${Live.on ? 'joined' : 'mentors led'} $events events and contributed ${_fmt(hours)} hours — recognitions highlight the strongest mentors for the period.',
                9,
                470,
              )
              .indexed) {
        c.t(l, 60, 494.0 + i * 13, 9, color: _navy);
      }
      footer(c, 6);
    }

    // ===== 7 · Students not contributed yet =====
    {
      final c = page();
      header(c);
      sectionTitle(
        c,
        'Students Not Contributed Yet',
        Live.on
            ? 'Some of the ${_fmt(_counts['nonVolunteered'] as num)} students with no service hours yet'
            : 'Registered volunteers with no hours logged in ${p.sub}',
        90,
      );
      table(
        c,
        x: 40,
        yTop: 128,
        cols: [230, 165, 120],
        headers: ['Volunteer', 'College', 'Last Participated'],
        align: ['left', 'left', 'center'],
        rows: [
          for (final s in jsonList(a['inactiveStudents']))
            [s['name'] as String, s['college'] as String, s['last'] as String],
        ],
        rowH: 24,
      );
      c.roundRect(40, 388, 515, 92, 14, fill: _cream, border: _creamBorder);
      c.t('Recommended action', 60, 414, 10.5, b: true, color: _navy);
      for (final (i, l)
          in c
              .wrap(
                'These students have not logged any volunteer hours recently. A re-engagement announcement through Pulse, a low-commitment campus event, or a mentor check-in from a top alumni could bring them back to active volunteering.',
                9,
                480,
              )
              .indexed) {
        c.t(l, 60, 434.0 + i * 13, 9);
      }
      footer(c, 7);
    }

    // ===== 8 · Colleges contributing the least =====
    {
      final c = page();
      header(c);
      sectionTitle(
        c,
        'Colleges Contributing the Least',
        'Ranked by total volunteer hours — lowest first',
        90,
      );
      final colleges = jsonList(a['collegeContribution']);
      final totalAll = colleges.fold<int>(
        0,
        (s, x) => s + (x['hours'] as num).toInt(),
      );
      table(
        c,
        x: 40,
        yTop: 128,
        cols: [200, 110, 125, 80],
        headers: ['College', 'Volunteers', 'Hours Contributed', 'Share'],
        align: ['left', 'center', 'right', 'right'],
        rows: [
          for (final x in colleges)
            [
              x['college'] as String,
              '${x['volunteers']}',
              '${_fmt(x['hours'] as num)} hrs',
              '${((x['hours'] as num) / math.max(1, totalAll) * 100).round()}%',
            ],
        ],
        rowH: 24,
        totalRow: [
          Live.on ? 'These ${colleges.length} colleges' : 'All colleges',
          '${colleges.fold<int>(0, (s, x) => s + (x['volunteers'] as num).toInt())}',
          '${_fmt(totalAll)} hrs',
          '100%',
        ],
      );
      c.roundRect(40, 452, 515, 84, 14, fill: _yellowSoft);
      c.t('Focus areas for next month', 60, 476, 10.5, b: true, color: _navy);
      for (final (i, l)
          in c
              .wrap(
                Live.on
                    ? (colleges.isEmpty
                          ? 'No college has recorded hours yet.'
                          : '${colleges.take(3).map((x) => x['college']).join(', ')} contribute the fewest volunteer hours. Joint events with stronger colleges and announcements through Pulse should lift participation.')
                    : 'TCE Madurai, CIT Coimbatore and SSN Chennai contribute the fewest volunteer hours. Pairing each with a top-performing college such as SKCET for joint events, and announcing campus-specific opportunities through Pulse, should lift participation.',
                9,
                480,
              )
              .indexed) {
        c.t(l, 60, 496.0 + i * 13, 9);
      }
      footer(c, 8);
    }

    return doc.save();
  }
}

/// Export → native share/save sheet (React downloads the blob).
Future<void> exportReport(String period) async {
  final bytes = await ReportPdf.build(period);
  await Printing.sharePdf(bytes: bytes, filename: ReportPdf.fileName(period));
}
