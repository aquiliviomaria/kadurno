import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/components.dart';
import '../../app/navigation.dart';
import '../../app/providers.dart';
import '../../core/money/money.dart';
import '../foundation/foundation_service.dart';
import '../operations/operation_form.dart';

class CatalogToolsScreen extends ConsumerStatefulWidget {
  const CatalogToolsScreen({super.key, this.categories = false});
  final bool categories;
  @override
  ConsumerState<CatalogToolsScreen> createState() => _CatalogToolsScreenState();
}

class _CatalogToolsScreenState extends ConsumerState<CatalogToolsScreen> {
  FoundationService get s => ref.read(foundationProvider);
  late Future<void> loading;
  List<CatalogItem> products = [];
  List<Json> categories = [];
  List<BusinessRecord> suppliers = [];
  final selected = <String>{};
  @override
  void initState() {
    super.initState();
    loading = load();
  }

  Future<void> load() async {
    products = await s.listProducts();
    categories = await s.categories();
    suppliers = await s.records('contact');
  }

  Future<void> category([Json? row]) async {
    if (await operationForm(
          context,
          row == null ? 'Nova categoria' : 'Editar categoria',
          [
            OperationField(
              'name',
              'Nome da categoria',
              initial: row == null ? '' : label(row, 'name'),
            ),
          ],
          (v) => s.saveCategory(
            v['name']!,
            id: row == null ? null : label(row, 'id'),
          ),
        ) &&
        mounted) {
      setState(() => loading = load());
    }
  }

  Future<void> removeCategory(Json row) async {
    if (await operationForm(
          context,
          'Apagar categoria',
          [const OperationField('reason', 'Motivo')],
          (v) => s.deleteCategory(label(row, 'id'), v['reason']!),
          explanation:
              'Os produtos ficam sem categoria. O histórico é conservado.',
        ) &&
        mounted) {
      setState(() => loading = load());
    }
  }

  String money(int n) => Money(n).format(s.business!.currency);
  String unitCost(CatalogItem p) {
    final u = s.unitDefinition(p.product.unit);
    final target = switch (u.category) {
      'mass' => 'kg',
      'volume' => 'l',
      'count' => 'unit',
      _ => u.id,
    };
    final cost = proportional(
      p.product.costMinor,
      s.unitDefinition(target).factor,
      u.factor,
    );
    return '${money(cost)} / ${s.unitDefinition(target).symbol}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: const AppMenu(),
    appBar: AppBar(
      title: Text(widget.categories ? 'Categorias' : 'Comparar produtos'),
      leadingWidth: 56,
      leading: const AppNavigationLeading(),
    ),
    body: FutureBuilder<void>(
      future: loading,
      builder: (context, snap) {
        if (snap.hasError) return ErrorNotice(friendlyError(snap.error!));
        if (snap.connectionState != ConnectionState.done) {
          return const ContentSkeleton();
        }
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (widget.categories) ...[
              if (s.can(Capability.products))
                FilledButton.icon(
                  onPressed: category,
                  icon: const Icon(Icons.add),
                  label: const Text('Nova categoria'),
                ),
              for (final c in categories)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.category_outlined),
                    title: Text(label(c, 'name')),
                    subtitle: Text(
                      '${products.where((p) => p.category == label(c, 'name')).length} produtos',
                    ),
                    onTap: () => openSection(
                      context,
                      '/products?category=${Uri.encodeComponent(label(c, 'name'))}',
                    ),
                    trailing: s.can(Capability.products)
                        ? PopupMenuButton<String>(
                            tooltip: 'Acções da categoria',
                            onSelected: (v) =>
                                v == 'delete' ? removeCategory(c) : category(c),
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: 'edit',
                                child: Text('Actualizar categoria'),
                              ),
                              if (s.isAdmin)
                                const PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Apagar categoria'),
                                ),
                            ],
                          )
                        : null,
                  ),
                ),
            ] else ...[
              const Text(
                'Seleccione os produtos. A comparação usa os custos e fornecedores já registados.',
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in products)
                    FilterChip(
                      label: Text(p.product.name),
                      selected: selected.contains(p.product.id),
                      onSelected: (v) => setState(() {
                        if (v) {
                          selected.add(p.product.id);
                        } else {
                          selected.remove(p.product.id);
                        }
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              if (selected.isNotEmpty)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: [
                      for (final c in [
                        'Produto',
                        'Compra',
                        'Venda',
                        'Custo por medida',
                        'Margem',
                        'Fornecedor',
                      ])
                        DataColumn(label: Text(c)),
                    ],
                    rows: [
                      for (final p in products.where(
                        (p) => selected.contains(p.product.id),
                      ))
                        DataRow(
                          cells: [
                            DataCell(Text(p.product.name)),
                            DataCell(Text(money(p.product.costMinor))),
                            DataCell(Text(money(p.product.priceMinor))),
                            DataCell(Text(unitCost(p))),
                            DataCell(
                              Text(
                                p.product.priceMinor == 0
                                    ? '—'
                                    : '${((p.product.priceMinor - p.product.costMinor) * 100 / p.product.priceMinor).toStringAsFixed(1)}%',
                              ),
                            ),
                            DataCell(
                              Text(
                                suppliers
                                        .where(
                                          (c) =>
                                              c.id ==
                                              label(p.metadata, 'supplier'),
                                        )
                                        .firstOrNull
                                        ?.text('name') ??
                                    '—',
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
            ],
          ],
        );
      },
    ),
  );
}
