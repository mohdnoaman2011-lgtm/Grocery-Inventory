import 'dart:io';
import 'package:flutter/material.dart';
import '../state/app_state.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../models/categories.dart';
import '../models/product.dart';
import '../utils.dart';
import '../widgets/ui.dart';
import 'barcode_scanner_page.dart';
import '../widgets/dialogs.dart';
import 'product_form.dart';

/// شاشة المنتجات: إدارة قائمة المنتجات (إضافة وتعديل وحذف) مع التصفية بالفئة والبحث بالاسم أو الباركود.
class ProductsPage extends StatefulWidget {
  const ProductsPage({super.key});
  @override
  State<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends State<ProductsPage> {
  String q = '';
  String? cat;
  final qc = TextEditingController();

  @override
  void dispose() {
    qc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => watch((c) {
        final cs = Theme.of(c).colorScheme;

        // الفئات الموجودة فعلاً: القائمة المعتمدة أولاً ثم أي فئة أخرى
        final cats = <String>[
          ...kCategories.where((k) => state.products.any((p) => p.category == k)),
          ...state.products.map((p) => p.category).where((k) => k.isNotEmpty && !kCategories.contains(k)).toSet(),
        ];
        final sel = cats.contains(cat) ? cat : null;

        final list = state.products
            .where((p) =>
                (sel == null || p.category == sel) &&
                (p.name.contains(q) || (p.barcode ?? '').contains(q)))
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));

        Widget chip(String label, String? value) => Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                label: Text(label),
                selected: sel == value,
                shape: const StadiumBorder(),
                onSelected: (_) => setState(() => cat = value),
              ),
            );

        Widget swipeBg() => Container(
              decoration: BoxDecoration(color: cs.errorContainer, borderRadius: BorderRadius.circular(20)),
              padding: const EdgeInsets.symmetric(horizontal: 24),
              alignment: Alignment.center,
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Icon(Icons.delete_outline, color: cs.onErrorContainer),
              ),
            );

        Widget card(Product p) {
          final hasImg = p.imagePath != null && File(p.imagePath!).existsSync();
          return Dismissible(
            key: ValueKey(p.id),
            background: swipeBg(),
            secondaryBackground: swipeBg(),
            confirmDismiss: (_) => confirmDelete(c, p),
            onDismissed: (_) => state.remove(p),
            child: Surface(
              radius: 20,
              padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
              onTap: () => openForm(c, p),
              child: Row(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: hasImg
                      ? Image.file(File(p.imagePath!), width: 56, height: 56, fit: BoxFit.cover, cacheWidth: 168)
                      : Container(
                          width: 56,
                          height: 56,
                          color: kGreen.withAlpha(30),
                          child: Icon(categoryIcon(p.category), color: kGreen),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    Text('${p.category.isEmpty ? tr('uncategorized') : categoryLabel(p.category)} · ${p.qty} ${unitLabel(p.unit)}',
                        style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                    if (p.barcode != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Row(children: [
                          Icon(Icons.qr_code_2, size: 14, color: cs.onSurfaceVariant),
                          const SizedBox(width: 4),
                          Text(p.barcode!, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                        ]),
                      ),
                  ]),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(fmtNum(p.price), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  Text(tr('price'), style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
                ]),
                PopupMenuButton<String>(
                  onSelected: (v) async {
                    if (v == 'e') {
                      openForm(c, p);
                    } else if (await confirmDelete(c, p)) {
                      state.remove(p);
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'e', child: Text(tr('edit'))),
                    PopupMenuItem(value: 'd', child: Text(tr('delete'))),
                  ],
                ),
              ]),
            ),
          );
        }

        return Scaffold(
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => openForm(c),
            icon: const Icon(Icons.add),
            label: Text(tr('newProduct')),
          ),
          body: SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                child: Row(children: [
                  Expanded(child: Text(tr('products'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800))),
                  Text('${state.products.length}',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SearchBar(
                  hintText: tr('search'),
                  controller: qc,
                  leading: const Icon(Icons.search),
                  trailing: [
                    IconButton(
                      icon: const Icon(Icons.qr_code_scanner),
                      onPressed: () async {
                        final code = await scanBarcode(c);
                        if (code != null) {
                          qc.text = code;
                          setState(() => q = code);
                        }
                      },
                    ),
                  ],
                  elevation: const WidgetStatePropertyAll(0.0),
                  backgroundColor: WidgetStatePropertyAll(cs.surfaceContainerHigh),
                  onChanged: (v) => setState(() => q = v),
                ),
              ),
              if (cats.isNotEmpty) ...[
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(children: [
                    chip(tr('all'), null),
                    for (final k in cats) chip(categoryLabel(k), k),
                  ]),
                ),
              ],
              Expanded(
                child: list.isEmpty
                    ? Center(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.inventory_2_outlined, size: 56, color: cs.outline),
                          const SizedBox(height: 12),
                          Text(tr('empty'), style: TextStyle(color: cs.onSurfaceVariant, fontSize: 16)),
                          if (state.products.isEmpty) ...[
                            const SizedBox(height: 16),
                            FilledButton.tonalIcon(onPressed: () => openForm(c), icon: const Icon(Icons.add), label: Text(tr('addFirst'))),
                          ],
                        ]),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 14, 20, 96),
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) => card(list[i]),
                      ),
              ),
            ]),
          ),
        );
      });
}
