import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/components.dart';
import '../../app/navigation.dart';
import '../../app/providers.dart';
import '../foundation/foundation_service.dart';
import 'operations_screen.dart';

class PoultryHistoryScreen extends ConsumerStatefulWidget {
  const PoultryHistoryScreen({
    super.key,
    this.type = '',
    this.flockId = '',
    this.storeId = '',
  });
  final String type, flockId, storeId;
  @override
  ConsumerState<PoultryHistoryScreen> createState() =>
      _PoultryHistoryScreenState();
}

class _PoultryHistoryScreenState extends ConsumerState<PoultryHistoryScreen> {
  FoundationService get s => ref.read(foundationProvider);
  late Future<void> loading;
  List<BusinessRecord> flocks = [], events = [];
  late String type = widget.type;
  late String batch = widget.flockId;
  DateTimeRange? range;
  Json report = {};
  List<BusinessRecord> purchases = [];
  @override
  void initState() {
    super.initState();
    loading = load();
  }

  Future<void> load() async {
    final service = s;
    final scoped = widget.storeId.isNotEmpty;
    final batches = (await service.records(
      'flock',
      allStores: scoped,
    )).where((r) => !scoped || r.storeId == widget.storeId).toList();
    final records = (await service.records(
      'flock_event',
      allStores: scoped,
    )).where((r) => !scoped || r.storeId == widget.storeId).toList();
    purchases = (await service.records(
      'resource_purchase',
      allStores: scoped,
    )).where((r) => !scoped || r.storeId == widget.storeId).toList();
    if (!scoped && service.can(Capability.reports)) {
      report = await service.report(
        module: 'poultry',
        from: range?.start,
        to: range?.end.add(const Duration(days: 1)),
      );
    }
    if (mounted) {
      flocks = batches;
      events = records;
    }
  }

  Future<void> period() async {
    final selected = await showDateRangePicker(
      context: context,
      initialDateRange: range,
      firstDate: DateTime(2000),
      lastDate: DateTime(2200),
      helpText: 'Período do relatório',
      saveText: 'Escolher',
    );
    if (selected != null && mounted) {
      setState(() {
        range = selected;
        loading = load();
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: const AppMenu(),
    appBar: AppBar(
      leadingWidth: 56,
      leading: const AppNavigationLeading(),
      title: const Text('Histórico dos frangos'),
    ),
    bottomNavigationBar: const PrimaryNavigation(selected: '/poultry'),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 850),
          child: FutureBuilder<void>(
            future: loading,
            builder: (context, snap) {
              if (snap.hasError) {
                return ErrorNotice(friendlyError(snap.error!));
              }
              if (snap.connectionState != ConnectionState.done) {
                return const ContentSkeleton();
              }
              final rows =
                  events.where((r) {
                      final date = DateTime.tryParse(r.text('date'));
                      return (type.isEmpty || r.text('kind') == type) &&
                          (batch.isEmpty || r.text('flock') == batch) &&
                          (range == null ||
                              (date != null &&
                                  !date.isBefore(range!.start) &&
                                  date.isBefore(
                                    range!.end.add(const Duration(days: 1)),
                                  )));
                    }).toList()
                    ..sort((a, b) => b.text('date').compareTo(a.text('date')));
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (report.isNotEmpty && widget.type.isEmpty)
                    SectionCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Resultados de Frangos',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          for (final e in const {
                            'revenue': 'Vendas',
                            'cogs': 'Custo das aves vendidas',
                            'expense': 'Perdas',
                            'profit': 'Resultado realizado',
                            'cash': 'Entradas menos saídas',
                            'stockValue': 'Recursos e aves disponíveis',
                          }.entries)
                            Text(
                              '${e.value}: ${signedMoney(amount(report, e.key), s.business!.currency)}',
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 16),
                  choiceField(
                    label: 'Lote',
                    value: batch,
                    options: {
                      '': 'Todos os lotes',
                      for (final f in flocks) f.id: f.text('name'),
                    },
                    onChanged: (v) => setState(() => batch = v),
                  ),
                  choiceField(
                    label: 'Acontecimento',
                    value: type,
                    options: {'': 'Todos', ...flockKinds},
                    onChanged: (v) => setState(() => type = v),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: period,
                        icon: const Icon(Icons.date_range),
                        label: Text(
                          range == null
                              ? 'Escolher datas'
                              : '${range!.start.day}/${range!.start.month}/${range!.start.year} — ${range!.end.day}/${range!.end.month}/${range!.end.year}',
                        ),
                      ),
                      if (range != null)
                        TextButton(
                          onPressed: () => setState(() {
                            range = null;
                            loading = load();
                          }),
                          child: const Text('Todas as datas'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '${rows.length} registos',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (rows.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('Ainda não há acontecimentos neste período.'),
                    ),
                  if (batch.isEmpty && (type.isEmpty || type == 'cost'))
                    for (final p in purchases.where(
                      (p) =>
                          range == null ||
                          (!p.createdAt.isBefore(range!.start) &&
                              p.createdAt.isBefore(
                                range!.end.add(const Duration(days: 1)),
                              )),
                    ))
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.local_shipping_outlined),
                          title: const Text('Compra de recurso avícola'),
                          subtitle: Text(
                            '${quantityText(p.number('quantity'))} ${p.text('unit')} · ${signedMoney(p.number('total'), s.business!.currency)} · ${p.createdAt.toLocal().toString().substring(0, 16)}',
                          ),
                        ),
                      ),
                  for (final r in rows)
                    Card(
                      child: ListTile(
                        title: Text(
                          '${flockKinds[r.text('kind')]} · ${flocks.where((f) => f.id == r.text('flock')).firstOrNull?.text('name') ?? 'Lote'}',
                        ),
                        subtitle: Text(
                          '${r.text('date')} · ${r.text('user')}\n${r.number('count')} aves · ${r.text('kind') == 'weight' ? 'Peso médio: ' : 'Quantidade: '}${quantityText(r.number('quantity'))}${r.text('kind') == 'weight' ? ' kg' : ''}\nValor: ${signedMoney(r.number('value'), s.business!.currency)} · Custo consumido: ${signedMoney(r.number('cost'), s.business!.currency)}\n${r.text('note')}',
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}
