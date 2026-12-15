import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../backend/live.dart';
import '../data/mock_data.dart';

/// Port of `src/lib/guide-pdf.ts` (jsPDF) using the low-level `pdf` API with
/// the same millimetre coordinates, fonts, colours and pagination.
class GuidePdf {
  static const _mm = PdfPageFormat.mm;
  static const double _w = 210, _h = 297, _m = 18, _cw = _w - _m * 2;

  static Future<Uint8List> build(Json op, {AssetBundle? bundle}) async {
    final doc = PdfDocument();
    // Helvetica's WinAnsi encoding cannot represent every character in the
    // guide text (e.g. "—"), so use the DejaVu Sans pair the React report PDF
    // already ships for Unicode coverage.
    final b = bundle ?? rootBundle;
    final regular = PdfTtfFont(
      doc,
      await b.load('assets/public/fonts/dejavu-sans.ttf'),
    );
    final bold = PdfTtfFont(
      doc,
      await b.load('assets/public/fonts/dejavu-sans-bold.ttf'),
    );
    PdfImage? logo;
    try {
      final bytes = (await b.load(
        'assets/public/brand/maatram-foundation-logo.png',
      )).buffer.asUint8List();
      logo = PdfImage.file(doc, bytes: bytes);
    } catch (_) {
      // logo optional (same as the React implementation)
    }

    const yellow = PdfColor(245 / 255, 184 / 255, 0);
    const dark = PdfColor(26 / 255, 26 / 255, 26 / 255);
    const grey = PdfColor(100 / 255, 100 / 255, 100 / 255);

    final pages = <PdfPage>[];
    late PdfGraphics g;
    double y = 0;

    PdfPage newPage() {
      final p = PdfPage(doc, pageFormat: PdfPageFormat.a4);
      pages.add(p);
      g = p.getGraphics();
      return p;
    }

    // jsPDF-style helpers (top-left origin, mm units).
    void fillRect(double x, double yy, double w, double h, PdfColor c) {
      g
        ..setFillColor(c)
        ..drawRect(x * _mm, (_h - yy - h) * _mm, w * _mm, h * _mm)
        ..fillPath();
    }

    void roundRect(
      double x,
      double yy,
      double w,
      double h,
      double r,
      PdfColor c,
    ) {
      g
        ..setFillColor(c)
        ..drawRRect(
          x * _mm,
          (_h - yy - h) * _mm,
          w * _mm,
          h * _mm,
          r * _mm,
          r * _mm,
        )
        ..fillPath();
    }

    void circle(double cx, double cy, double r, PdfColor c) {
      g
        ..setFillColor(c)
        ..drawEllipse(cx * _mm, (_h - cy) * _mm, r * _mm, r * _mm)
        ..fillPath();
    }

    void line(double x1, double y1, double x2, double y2, PdfColor c) {
      g
        ..setStrokeColor(c)
        ..setLineWidth(0.2 * _mm)
        ..moveTo(x1 * _mm, (_h - y1) * _mm)
        ..lineTo(x2 * _mm, (_h - y2) * _mm)
        ..strokePath();
    }

    double width(PdfFont f, double size, String t) =>
        f.stringMetrics(t).width * size / _mm;

    void text(
      String t,
      double x,
      double yy,
      PdfFont f,
      double size,
      PdfColor c, {
      String align = 'left',
    }) {
      var xx = x;
      if (align == 'right') xx = x - width(f, size, t);
      if (align == 'center') xx = x - width(f, size, t) / 2;
      g
        ..setFillColor(c)
        ..drawString(f, size, t, xx * _mm, (_h - yy) * _mm);
    }

    List<String> split(String t, PdfFont f, double size, double maxW) {
      final out = <String>[];
      for (final para in t.split('\n')) {
        var cur = '';
        for (final word in para.split(' ')) {
          final next = cur.isEmpty ? word : '$cur $word';
          if (width(f, size, next) > maxW && cur.isNotEmpty) {
            out.add(cur);
            cur = word;
          } else {
            cur = next;
          }
        }
        out.add(cur);
      }
      return out;
    }

    void ensure(double h) {
      if (y + h > 282) {
        newPage();
        fillRect(0, 0, _w, 4, yellow);
        y = 18;
      }
    }

    // header
    newPage();
    fillRect(0, 0, _w, 4, yellow);
    if (logo != null) {
      g.drawImage(logo, _m * _mm, (_h - 10 - 16.4) * _mm, 37 * _mm, 16.4 * _mm);
    }
    text('EVENT GUIDE', _w - _m, 17, bold, 10, grey, align: 'right');
    text(
      'Maatram Volunteer Programme',
      _w - _m,
      22,
      regular,
      8,
      grey,
      align: 'right',
    );
    line(_m, 31, _w - _m, 31, const PdfColor(230 / 255, 230 / 255, 230 / 255));
    y = 40;

    text(op['name'] as String, _m, y, bold, 22, dark);
    y += 3;
    fillRect(_m, y, 30, 1.4, yellow);
    y += 8;
    final desc = split(op['description'] as String, regular, 11, _cw);
    for (var i = 0; i < desc.length; i++) {
      text(desc[i], _m, y + i * 11 * 1.15 * 0.3528, regular, 11, grey);
    }
    y += desc.length * 5 + 6;

    final info = <(String, String)>[
      ('Category', op['category'] as String),
      ('Location', op['location'] as String),
      ('Date', op['date'] as String),
      ('Time', op['time'] as String),
      ('Volunteers', '${op['joined']} / ${op['capacity']} joined'),
      ('Slots Left', '${(op['capacity'] as num) - (op['joined'] as num)}'),
    ];
    const cw = (_cw - 6) / 3, ch = 18.0;
    for (var i = 0; i < info.length; i++) {
      final x = _m + (i % 3) * (cw + 3);
      final yy = y + (i ~/ 3) * (ch + 3);
      roundRect(x, yy, cw, ch, 2, const PdfColor(1, 248 / 255, 225 / 255));
      text(info[i].$1.toUpperCase(), x + 4, yy + 6.5, regular, 8, grey);
      text(info[i].$2, x + 4, yy + 13, bold, 10.5, dark);
    }
    y += ch * 2 + 13;

    final guide = guideOf(op);
    for (var i = 0; i < guide.length; i++) {
      final gd = guide[i];
      ensure(22);
      circle(_m + 4, y - 1.5, 4, yellow);
      text('${i + 1}', _m + 4, y, bold, 10, dark, align: 'center');
      text(gd['title'] as String, _m + 12, y, bold, 14, dark);
      y += 8;
      final bulleted = gd['title'] != 'Purpose';
      for (final ln in (gd['text'] as String).split('\n')) {
        final t = ln.replaceFirst(' — ', '  —  ').replaceFirst(' · ', ', ');
        final wrapped = split(t, regular, 10.5, _cw - 18);
        ensure(wrapped.length * 5 + 2);
        if (bulleted) circle(_m + 14, y - 1.3, 0.9, yellow);
        for (var k = 0; k < wrapped.length; k++) {
          text(
            wrapped[k],
            _m + (bulleted ? 18 : 12),
            y + k * 10.5 * 1.15 * 0.3528,
            regular,
            10.5,
            const PdfColor(60 / 255, 60 / 255, 60 / 255),
          );
        }
        y += wrapped.length * 5 + 1;
      }
      y += 2;
      if (i < guide.length - 1) {
        line(
          _m,
          y,
          _w - _m,
          y,
          const PdfColor(238 / 255, 238 / 255, 238 / 255),
        );
      }
      y += 5;
    }

    for (var p = 0; p < pages.length; p++) {
      g = pages[p].getGraphics();
      text(
        'Maatram Foundation  ·  Thank you for volunteering!',
        _m,
        290,
        regular,
        8,
        grey,
      );
      text(
        'Page ${p + 1} of ${pages.length}',
        _w - _m,
        290,
        regular,
        8,
        grey,
        align: 'right',
      );
    }
    return Uint8List.fromList(await doc.save());
  }

  static String fileName(Json op) =>
      'Maatram-${(op['name'] as String).replaceAll(RegExp(r'\s+'), '-')}-Guide.pdf';
}

/// Port of `downloadGuide()` — builds the PDF and hands it to the platform
/// share/save sheet (the Android equivalent of a browser download).
Future<void> downloadGuide(Json op) async {
  final bytes = await GuidePdf.build(op);
  await Printing.sharePdf(bytes: bytes, filename: GuidePdf.fileName(op));
}
