import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/components.dart';
import '../../app/navigation.dart';
import '../../app/providers.dart';
import '../../core/money/money.dart';
import '../foundation/foundation_service.dart';
import '../products/product_thumbnail.dart';
import 'operations_screen.dart';

/// Reads the original document without copying it or changing the active store.
class DebtSourceScreen extends ConsumerStatefulWidget {
  const DebtSourceScreen({super.key, required this.debtId});
  final String debtId;
  @override
  ConsumerState<DebtSourceScreen> createState() => _DebtSourceScreenState();
}

class _DebtSourceScreenState extends ConsumerState<DebtSourceScreen> {
  late final source = ref.read(foundationProvider).debtSource(widget.debtId);
  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: const AppMenu(),
    appBar: AppBar(
      title: const Text('Registo de origem'),
      leadingWidth: 56,
      leading: const AppNavigationLeading(),
    ),
    body: FutureBuilder<BusinessRecord>(
      future: source,
      builder: (context, snap) {
        if (snap.hasError) return ErrorNotice(friendlyError(snap.error!));
        if (!snap.hasData) return const ContentSkeleton();
        final r = snap.data!, s = ref.read(foundationProvider);
        String money(int n) => Money(n).format(s.business!.currency);
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(switch (r.kind) {
                    'sale' => 'Venda da Loja',
                    'purchase' => 'Compra da Loja',
                    'flock' => 'Compra de pintos',
                    'flock_event' => 'Operação de Frangos',
                    'finance_entry' => 'Empréstimo / movimento',
                    _ => 'Dívida registada',
                  }, style: Theme.of(context).textTheme.headlineSmall),
                  Text(r.text('storeName')),
                  Text(
                    'Data: ${r.createdAt.toLocal().toString().substring(0, 16)}',
                  ),
                  Text('Responsável: ${r.text('author')}'),
                  if (r.text('name').isNotEmpty) Text(r.text('name')),
                  if (r.text('description').isNotEmpty)
                    Text(r.text('description')),
                  if (r.kind == 'flock_event') ...[
                    Text(flockKinds[r.text('kind')] ?? r.text('kind')),
                    Text('Lote: ${r.text('flockName')}'),
                    Text(
                      '${r.number('count')} aves · ${quantityText(r.number('quantity'))}',
                    ),
                  ],
                  if (r.kind == 'flock') ...[
                    ProductThumbnail(
                      photo: r.text('photo'),
                      name: r.text('name'),
                      size: 100,
                    ),
                    Text(
                      '${r.number('initial')} pintos · ${r.number('alive')} aves actuais',
                    ),
                  ],
                  if (r.kind == 'sale') ...[
                    for (final raw in r.data['lines'] as List)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${raw['name']}'),
                        subtitle: Text(
                          '${quantityText(raw['quantity'] as int)} ${raw['unit']} × ${money(raw['unitPrice'] as int)}',
                        ),
                        trailing: Text(money(raw['total'] as int)),
                      ),
                  ],
                  if (r.kind == 'purchase') ...[
                    Text(r.text('productName')),
                    Text('Quantidade: ${quantityText(r.number('quantity'))}'),
                  ],
                  if (r.kind == 'flock' || r.kind == 'flock_event')
                    TextButton.icon(
                      onPressed: () => openSection(
                        context,
                        '/poultry/history?flock=${r.kind == 'flock' ? r.id : r.text('flock')}&store=${r.storeId}',
                      ),
                      icon: const Icon(Icons.egg_outlined),
                      label: const Text('Abrir lote de origem'),
                    ),
                  Text('Valor original: ${money(r.number('originalTotal'))}'),
                  Text('Pago no registo: ${money(r.number('originalPaid'))}'),
                  if (r.text('note').isNotEmpty) Text(r.text('note')),
                  if (r.text('notes').isNotEmpty) Text(r.text('notes')),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}
