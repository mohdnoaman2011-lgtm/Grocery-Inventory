import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../state/app_state.dart';
import '../l10n/strings.dart';
import '../models/categories.dart';
import '../models/product.dart';
import '../models/stock_count.dart';
import '../utils.dart';

/// يبني ملف PDF لتقرير المخزون. خط Cairo مضمّن في التطبيق (مع إضافة أشكال الحروف المعزولة إلى جدول الخط ليقرأها مُنشئ PDF).
Future<Uint8List> buildReportPdf() async {
  final font = pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo-Regular.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo-Bold.ttf'));
  final dir = state.isAr ? pw.TextDirection.rtl : pw.TextDirection.ltr;

  const green = PdfColor.fromInt(0xFF1F6F54);
  const light = PdfColor.fromInt(0xFFDDEFE6);
  const muted = PdfColor.fromInt(0xFF4F5B55);
  const redC = PdfColor.fromInt(0xFF8C1D18);
  const amber = PdfColor.fromInt(0xFF7A4B00);

  pw.Widget t(String s, {double size = 10.5, bool b = false, PdfColor? color}) => pw.Text(
        s,
        textDirection: dir,
        style: pw.TextStyle(font: b ? bold : font, fontSize: size, color: color),
      );
  pw.Widget row(List<pw.Widget> kids) =>
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: kids);
  pw.Widget h2(String k) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
        child: t(tr(k), size: 13.5, b: true, color: green),
      );

  // ───── البيانات ─────
  final ps = state.products;
  final value = state.value;
  final saleValue = ps.fold(0.0, (a, p) => a + p.price * p.qty);
  final byCat = <String, double>{};
  for (final p in ps) {
    byCat[p.category] = (byCat[p.category] ?? 0) + p.cost * p.qty;
  }
  final cats = byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  final low = ps.where((p) => p.status == Status.low).toList();
  final exp = ps.where((p) => p.status == Status.expiring || p.status == Status.expired).toList();
  final sorted = [...ps]..sort((a, b) => a.name.compareTo(b.name));
  StockCount? last;
  if (state.counts.isNotEmpty) last = state.counts.reduce((a, b) => a.date.isAfter(b.date) ? a : b);
  final now = DateTime.now();

  pw.Widget box(String label, String v, {PdfColor? color}) => pw.Expanded(
        child: pw.Container(
          margin: const pw.EdgeInsets.symmetric(horizontal: 3),
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(color: light, borderRadius: pw.BorderRadius.all(pw.Radius.circular(8))),
          child: pw.Column(
            crossAxisAlignment: state.isAr ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
            children: [t(label, size: 9.5, color: muted), pw.SizedBox(height: 4), t(v, size: 15, b: true, color: color)],
          ),
        ),
      );

  pw.Widget catRow(MapEntry<String, double> e) {
    final f = value == 0 ? 0.0 : (e.value / value).clamp(0.0, 1.0);
    const w = 150.0;
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: row([
        pw.Expanded(flex: 4, child: t(e.key.isEmpty ? tr('uncategorized') : categoryLabel(e.key))),
        pw.Expanded(flex: 2, child: t(fmt(e.value), b: true)),
        pw.Expanded(
          flex: 3,
          child: pw.Row(children: [
            pw.Container(width: w * f, height: 6, color: green),
            pw.Container(width: w * (1 - f), height: 6, color: light),
          ]),
        ),
        pw.SizedBox(width: 34, child: t('${value == 0 ? 0 : (e.value / value * 100).round()}%', size: 9, color: muted)),
      ]),
    );
  }

  pw.Widget listRow(Product p) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
        child: row([
          pw.Expanded(flex: 5, child: t(p.name)),
          pw.Expanded(
            flex: 3,
            child: t(p.status == Status.low || p.expiry == null ? '${p.qty} / ${p.minQty}' : fmtDate(p.expiry!), size: 9.5, color: muted),
          ),
          pw.Expanded(flex: 2, child: t(p.status.label, size: 9.5, b: true, color: p.status == Status.low ? amber : redC)),
        ]),
      );

  pw.Widget cell(String s, int flex, {bool b = false, PdfColor? color}) =>
      pw.Expanded(flex: flex, child: t(s, size: 9.5, b: b, color: color));
  pw.Widget tableRow(List<String> c, {bool head = false}) => pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: pw.BoxDecoration(
          color: head ? green : null,
          border: head ? null : pw.Border(bottom: pw.BorderSide(color: PdfColor.fromInt(0xFFDDE3DF), width: 0.5)),
        ),
        child: row([
          cell(c[0], 5, b: head, color: head ? PdfColors.white : null),
          cell(c[1], 4, b: head, color: head ? PdfColors.white : null),
          cell(c[2], 2, b: head, color: head ? PdfColors.white : null),
          cell(c[3], 2, b: head, color: head ? PdfColors.white : null),
          cell(c[4], 3, b: head, color: head ? PdfColors.white : null),
          cell(c[5], 3, b: head, color: head ? PdfColors.white : null),
        ]),
      );

  final doc = pw.Document(title: '${tr('app')} - ${tr('reports')}');
  doc.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 32, 32, 40),
        textDirection: dir,
        theme: pw.ThemeData.withFont(base: font, bold: bold),
      ),
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.center,
        child: pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}',
            style: pw.TextStyle(font: font, fontSize: 9, color: muted)),
      ),
      build: (ctx) => [
        row([
          t('${tr('app')} - ${tr('reports')}', size: 18, b: true, color: green),
          pw.Spacer(),
          t('${tr('rpGenerated')}: ${fmtDate(now)} ${fmtTime(now)}', size: 9.5, color: muted),
        ]),
        pw.SizedBox(height: 6),
        pw.Divider(color: green, thickness: 1.2),
        h2('rpSummary'),
        row([
          box(tr('profit'), fmt(state.profit), color: green),
          box(tr('saleValue'), fmt(saleValue)),
          box(tr('stockValue'), fmt(value)),
        ]),
        h2('rpByCat'),
        for (final e in cats) catRow(e),
        h2('rpStatus'),
        row([
          for (final s in Status.values.reversed)
            pw.Expanded(child: t('${s.label}: ${ps.where((p) => p.status == s).length}', b: true)),
        ]),
        if (low.isNotEmpty) ...[h2('rpLow'), for (final p in low.take(15)) listRow(p)],
        if (exp.isNotEmpty) ...[h2('rpExp'), for (final p in exp.take(15)) listRow(p)],
        h2('rpLast'),
        if (last == null)
          t(tr('rpNoCount'), color: muted)
        else
          row([
            t('${fmtDate(last.date)} ${fmtTime(last.date)}', b: true),
            pw.SizedBox(width: 14),
            t('${tr('rpMatched')}: ${last.matched}'),
            pw.SizedBox(width: 14),
            t('${tr('rpDiffs')}: ${last.mismatches}'),
            pw.SizedBox(width: 14),
            t('${tr('rpShortage')}: ${last.shortageUnits}', color: redC),
            pw.SizedBox(width: 14),
            t('${tr('rpSurplus')}: ${last.surplusUnits}', color: amber),
          ]),
        h2('rpProducts'),
        tableRow([tr('name'), tr('category'), tr('qty'), tr('price'), tr('stockValue'), state.isAr ? 'الحالة' : 'Status'], head: true),
        for (final p in sorted)
          tableRow([
            p.name,
            p.category.isEmpty ? tr('uncategorized') : categoryLabel(p.category),
            '${p.qty}',
            fmtNum(p.price),
            fmt(p.cost * p.qty),
            p.status.label,
          ]),
      ],
    ),
  );
  return doc.save();
}
