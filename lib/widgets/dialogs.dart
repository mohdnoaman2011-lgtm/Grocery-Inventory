import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import '../models/product.dart';

/// نافذة تأكيد حذف منتج. ترجع true إذا أكّد المستخدم.
Future<bool> confirmDelete(BuildContext c, Product p) async {
  final yes = await showDialog<bool>(
    context: c,
    builder: (d) => AlertDialog(
      icon: const Icon(Icons.delete_outline),
      title: Text(tr('delTitle')),
      content: Text(tr('delMsg').replaceFirst('%s', p.name)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('cancel'))),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB3261E)),
          onPressed: () => Navigator.pop(d, true),
          child: Text(tr('yesDelete')),
        ),
      ],
    ),
  );
  return yes == true;
}
