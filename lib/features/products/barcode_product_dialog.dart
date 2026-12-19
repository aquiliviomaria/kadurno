import '../../app/components.dart';

import 'package:flutter/material.dart';

import '../../core/money/money.dart';
import '../foundation/foundation_service.dart';
import 'product_thumbnail.dart';

/// Returns true when the user chooses the stock-entry flow.
Future<bool> showBarcodeProduct(
  BuildContext context,
  FoundationService s,
  CatalogItem item,
) async {
  final rows = await s.stock();
  if (!context.mounted) return false;
  final stock = rows.where((r) => r['id'] == item.product.id).firstOrNull;
  return await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          icon: const DialogEmblem(
            Icons.inventory_2_rounded,
            color: Color(0xFF3478F6),
          ),
          title: const Text('Produto já registado'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ProductThumbnail(
                name: item.product.name,
                category: item.category,
                photo: label(item.metadata, 'photo'),
              ),
              Text(item.product.name),
              Text('Unidade: ${s.unitLabels[item.product.unit]}'),
              Text('Compra: ${Money(item.product.costMinor).format('MZN')}'),
              Text('Venda: ${Money(item.product.priceMinor).format('MZN')}'),
              Text(
                'Stock: ${quantityText(amount(stock ?? {}, 'quantity'))} ${s.unitLabels[item.product.unit]}',
              ),
              if (!item.product.active)
                const Text(
                  'Produto desactivado. Active-o antes de registar stock.',
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Fechar'),
            ),
            if (s.can(Capability.inventory) && item.product.active)
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Adicionar stock'),
              ),
          ],
        ),
      ) ??
      false;
}
