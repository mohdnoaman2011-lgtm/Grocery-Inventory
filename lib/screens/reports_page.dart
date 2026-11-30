import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../state/app_state.dart';
import '../l10n/strings.dart';
import '../models/categories.dart';
import '../models/product.dart';
import '../models/stock_count.dart';
import '../utils.dart';
import '../services/report_pdf.dart';
import '../widgets/status_chip.dart';
import '../widgets/ui.dart';
import 'counts_history_page.dart';

/// شاشة التقارير: ملخص القيمة، التوزيع حسب الفئة، حالة المخزون، النواقص والصلاحية، وآخر جرد.
class ReportsPage extends StatelessWidget {
  const ReportsPage({super.key});

  String _csv() {
    String q(Object? v) => '"${(v ?? '').toString().replaceAll('"', '""')}"';
    final head = [
      tr('name'), tr('category'), state.isAr ? 'الباركود' : 'Barcode', tr('qty'), tr('unit'), tr('min'),
      tr('cost'), tr('price'), tr('stockValue'), tr('expiry'), state.isAr ? 'الحالة' : 'Status',
    ];
    final rows = <String>[head.map(q).join(',')];
    final list = [...state.products]..sort((a, b) => a.name.compareTo(b.name));
    for (final p in list) {
      rows.add([
        p.name, categoryLabel(p.category), p.barcode ?? '', p.qty, unitLabel(p.unit), p.minQty, p.cost, p.price,
        p.cost * p.qty, p.expiry == null ? '' : fmtDate(p.expiry!), p.status.label,
      ].map(q).join(','));
    }
    return rows.join('\r\n');
  }

  Future<void> _export(BuildContext c) async {
    final m = ScaffoldMessenger.of(c);
    try {
      final bytes = Uint8List.fromList(utf8.encode('\uFEFF${_csv()}'));
      final path = await FilePicker.platform.saveFile(
        dialogTitle: tr('rpExport'),
        fileName: 'inventory_report_${fmtDate(DateTime.now()).replaceAll('/', '-')}.csv',
        bytes: bytes,
        type: FileType.any,
      );
      if (path != null) m.showSnackBar(SnackBar(content: Text(tr('saved'))));
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _exportPdf(BuildContext c) async {
    final m = ScaffoldMessenger.of(c);
    try {
      final bytes = await buildReportPdf();
      final path = await FilePicker.platform.saveFile(
        dialogTitle: tr('rpPdf'),
        fileName: 'inventory_report_${fmtDate(DateTime.now()).replaceAll('/', '-')}.pdf',
        bytes: bytes,
        type: FileType.any,
      );
      if (path != null) m.showSnackBar(SnackBar(content: Text(tr('saved'))));
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) => watch((c) {
        final cs = Theme.of(c).colorScheme;
        final br = Theme.of(c).brightness;
        final ps = state.products;

        final saleValue = ps.fold(0.0, (a, p) => a + p.price * p.qty);
        final byCat = <String, double>{};
        for (final p in ps) {
          byCat[p.category] = (byCat[p.category] ?? 0) + p.cost * p.qty;
        }
        final cats = byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
        final total = state.value;
        final statusCount = {for (final s in Status.values) s: ps.where((p) => p.status == s).length};
        final low = ps.where((p) => p.status == Status.low).take(5).toList();
        final exp = ps.where((p) => p.status == Status.expiring || p.status == Status.expired).take(5).toList();
        StockCount? last;
        if (state.counts.isNotEmpty) last = state.counts.reduce((a, b) => a.date.isAfter(b.date) ? a : b);

        const statusColors = {
          Status.ok: Color(0xFF2E9E78),
          Status.low: Color(0xFFE0A21B),
          Status.expiring: Color(0xFFE4872E),
          Status.expired: Color(0xFFC9382E),
        };

        Widget section(String k, Widget child) => Padding(
              padding: const EdgeInsets.only(top: 22),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
                  child: Text(tr(k), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                ),
                child,
              ]),
            );

        Widget tile(String k, double v, {Color? color}) => Expanded(
              child: Surface(
                radius: 20,
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr(k), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, height: 1.3, color: cs.onSurfaceVariant)),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: CountUp(v, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color)),
                  ),
                ]),
              ),
            );

        Widget listRows(List<Product> items) => items.isEmpty
            ? Surface(
                child: Row(children: [
                  Icon(Icons.check_circle_outline, color: Status.ok.fg(br)),
                  const SizedBox(width: 10),
                  Text(tr('rpNone'), style: const TextStyle(fontWeight: FontWeight.w600)),
                ]),
              )
            : Column(children: [
                for (final p in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Surface(
                      radius: 18,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text(
                              p.status == Status.low || p.expiry == null
                                  ? '${tr('qty')}: ${p.qty} / ${p.minQty}'
                                  : fmtDate(p.expiry!),
                              style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                            ),
                          ]),
                        ),
                        StatusChip(p.status),
                      ]),
                    ),
                  ),
              ]);

        return Scaffold(
          body: SafeArea(
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 24), children: [
              Text(tr('reports'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
              if (ps.isNotEmpty) ...[
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                    flex: 3,
                    child: FilledButton.icon(
                      onPressed: () => _exportPdf(c),
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: Text(tr('rpPdf')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: OutlinedButton.icon(
                      onPressed: () => _export(c),
                      icon: const Icon(Icons.table_chart_outlined),
                      label: const Text('CSV'),
                    ),
                  ),
                ]),
              ],
              if (ps.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 80),
                  child: Column(children: [
                    Icon(Icons.bar_chart, size: 64, color: cs.outline),
                    const SizedBox(height: 12),
                    Text(tr('emptyHome'), textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 15)),
                  ]),
                )
              else ...[
                section(
                  'rpSummary',
                  IntrinsicHeight(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      tile('stockValue', total),
                      const SizedBox(width: 10),
                      tile('saleValue', saleValue),
                      const SizedBox(width: 10),
                      tile('profit', state.profit, color: Status.ok.fg(br)),
                    ]),
                  ),
                ),
                section(
                  'rpByCat',
                  Surface(
                    child: Column(children: [
                      for (final e in cats.take(7))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(children: [
                            Row(children: [
                              Expanded(
                                child: Text(e.key.isEmpty ? tr('uncategorized') : categoryLabel(e.key),
                                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                              ),
                              Text(fmt(e.value), style: const TextStyle(fontWeight: FontWeight.w800)),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 40,
                                child: Text('${total == 0 ? 0 : (e.value / total * 100).round()}%',
                                    textAlign: TextAlign.end, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                              ),
                            ]),
                            const SizedBox(height: 6),
                            Container(
                              height: 8,
                              decoration: BoxDecoration(color: cs.primaryContainer.withAlpha(120), borderRadius: BorderRadius.circular(99)),
                              child: FractionallySizedBox(
                                alignment: AlignmentDirectional.centerStart,
                                widthFactor: total == 0 ? 0 : (e.value / total).clamp(0.02, 1.0),
                                child: Container(decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(99))),
                              ),
                            ),
                          ]),
                        ),
                    ]),
                  ),
                ),
                section(
                  'rpStatus',
                  Surface(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: SizedBox(
                          height: 14,
                          child: Row(children: [
                            for (final s in Status.values)
                              if (statusCount[s]! > 0) Expanded(flex: statusCount[s]!, child: Container(color: statusColors[s])),
                          ]),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Wrap(spacing: 16, runSpacing: 8, children: [
                        for (final s in Status.values)
                          Row(mainAxisSize: MainAxisSize.min, children: [
                            Container(width: 10, height: 10, decoration: BoxDecoration(color: statusColors[s], shape: BoxShape.circle)),
                            const SizedBox(width: 6),
                            Text('${s.label}  ${statusCount[s]}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          ]),
                      ]),
                    ]),
                  ),
                ),
                section('rpLow', listRows(low)),
                section('rpExp', listRows(exp)),
                section(
                  'rpLast',
                  Surface(
                    onTap: () => Navigator.of(c).push(MaterialPageRoute(builder: (_) => const CountsHistoryPage())),
                    child: last == null
                        ? Row(children: [
                            Icon(Icons.history, color: cs.onSurfaceVariant),
                            const SizedBox(width: 10),
                            Expanded(child: Text(tr('rpNoCount'), style: TextStyle(color: cs.onSurfaceVariant))),
                          ])
                        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              const Icon(Icons.history),
                              const SizedBox(width: 10),
                              Expanded(child: Text('${fmtDate(last.date)}  ${fmtTime(last.date)}', style: const TextStyle(fontWeight: FontWeight.w700))),
                              Icon(Icons.chevron_left, color: cs.onSurfaceVariant),
                            ]),
                            const SizedBox(height: 10),
                            Wrap(spacing: 14, runSpacing: 6, children: [
                              Text('${tr('rpMatched')}: ${last.matched}', style: const TextStyle(fontWeight: FontWeight.w600)),
                              Text('${tr('rpDiffs')}: ${last.mismatches}', style: const TextStyle(fontWeight: FontWeight.w600)),
                              Text('${tr('rpShortage')}: ${last.shortageUnits}', style: TextStyle(fontWeight: FontWeight.w600, color: Status.expired.fg(br))),
                              Text('${tr('rpSurplus')}: ${last.surplusUnits}', style: TextStyle(fontWeight: FontWeight.w600, color: Status.low.fg(br))),
                            ]),
                          ]),
                  ),
                ),
              ],
            ]),
          ),
        );
      });
}
