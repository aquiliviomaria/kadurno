import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/components.dart';
import '../../app/navigation.dart';
import '../../app/providers.dart';
import '../../app/motion.dart';
import '../../core/money/money.dart';
import '../foundation/foundation_service.dart';
import 'operation_form.dart';

const recordLabels = {
  'contact': 'Contacto',
  'sale': 'Venda da loja',
  'purchase': 'Compra',
  'adjustment': 'Ajuste de stock',
  'stock_intake': 'Entrada de stock',
  'debt': 'Dívida',
  'debt_payment': 'Pagamento',
  'manual_debt': 'Dívida registada',
  'finance_entry': 'Movimento financeiro',
  'flock': 'Lote de frangos',
  'flock_event': 'Registo do lote',
  'resource': 'Ração / medicamento',
  'resource_purchase': 'Compra avícola',
  'flock_photo': 'Fotografia do lote',
  'task': 'Tarefa',
  'equipment': 'Equipamento',
  'pricing_calculation': 'Cálculo de preço',
  'recurring': 'Despesa recorrente',
  'xitique': 'Xitique',
  'return': 'Devolução',
  'cash_session': 'Caixa',
};

class RecordsScreen extends ConsumerStatefulWidget {
  const RecordsScreen({super.key, this.recordId});
  final String? recordId;
  @override
  ConsumerState<RecordsScreen> createState() => _RecordsScreenState();
}

class _RecordsScreenState extends ConsumerState<RecordsScreen> {
  FoundationService get s => ref.read(foundationProvider);
  late Future<List<BusinessRecord>> data;
  bool deleted = false;
  String query = '';
  @override
  void initState() {
    super.initState();
    data = s.managedRecords();
  }

  void refresh() => setState(() => data = s.managedRecords(deleted: deleted));
  String title(BusinessRecord r) => r.text('name').isNotEmpty
      ? r.text('name')
      : r.text('description').isNotEmpty
      ? r.text('description')
      : recordLabels[r.kind] ?? 'Registo';
  Future<void> edit(BusinessRecord r) async {
    if (await operationForm(
      context,
      'Actualizar ${recordLabels[r.kind] ?? 'registo'}',
      [
        if (r.data.containsKey('name') || r.data.containsKey('description'))
          OperationField('name', 'Nome / descrição', initial: title(r)),
        OperationField(
          'notes',
          'Observações',
          initial: r.text('notes').isEmpty ? r.text('note') : r.text('notes'),
          optional: true,
        ),
      ],
      (v) =>
          s.updateRecordDetails(r.id, r.revision, v['name'] ?? '', v['notes']!),
      explanation: 'Valores e quantidades ficam no histórico. Para corrigir um movimento, o administrador pode anulá-lo e registar o correcto.',
    )) {
      refresh();
    }
  }

  Future<void> remove(BusinessRecord r) async {
    if (await operationForm(
      context,
      'Apagar / anular registo',
      [const OperationField('reason', 'Motivo')],
      (v) => s.deleteRecord(r.id, r.revision, v['reason']!),
      explanation: 'O registo sai da lista activa. Os movimentos são compensados e o histórico conserva o autor, a data e o motivo.',
    )) {
      refresh();
      if (mounted) {
        await showActionMotion(
          context,
          'record',
          'Registo anulado. Histórico conservado.',
        );
      }
    }
  }

  Future<void> view(BusinessRecord r) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(ctx).height * .72,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(title(r), style: Theme.of(ctx).textTheme.titleLarge),
            Text(
              '${recordLabels[r.kind] ?? 'Registo'} · ${r.createdAt.toLocal().toString().substring(0, 16)}',
            ),
            const SizedBox(height: 16),
            for (final field in const {
              'total': 'Total',
              'paid': 'Pago',
              'value': 'Valor',
              'cost': 'Custo',
              'revenue': 'Vendas',
              'price': 'Preço',
            }.entries)
              if (r.data[field.key] is int)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(field.value),
                  trailing: Text(
                    Money(r.number(field.key)).format(s.business!.currency),
                  ),
                ),
            for (final field in const {
              'count': 'Número de aves',
              'alive': 'Aves vivas',
              'dead': 'Mortes',
              'sold': 'Vendidas',
            }.entries)
              if (r.data[field.key] is int)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(field.value),
                  trailing: Text('${r.number(field.key)}'),
                ),
            for (final field in const {
              'phone': 'Telefone',
              'notes': 'Observações',
              'note': 'Observações',
              'date': 'Data',
              'deleteReason': 'Motivo da anulação',
              'user': 'Registado por',
              'due': 'Pagamento previsto',
            }.entries)
              if (r.text(field.key).isNotEmpty)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(field.value),
                  subtitle: Text(r.text(field.key)),
                ),
            if (r.kind == 'flock' && !deleted)
              FilledButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  context.push('/poultry/lot/${r.id}');
                },
                child: const Text('Ver lote e estatísticas'),
              ),
            if (!deleted) ...[
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  edit(r);
                },
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Actualizar'),
              ),
              if (s.isAdmin)
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    remove(r);
                  },
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Apagar / anular'),
                ),
            ],
          ],
        ),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: const AppMenu(),
    appBar: AppBar(
      leading: const AppNavigationLeading(),
      title: const Text('Registos e histórico'),
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            decoration: const InputDecoration(
              labelText: 'Pesquisar registos',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (v) => setState(() => query = v.toLowerCase()),
          ),
        ),
        SwitchListTile(
          title: const Text('Mostrar apagados / anulados'),
          value: deleted,
          onChanged: (v) {
            deleted = v;
            refresh();
          },
        ),
        Expanded(
          child: FutureBuilder<List<BusinessRecord>>(
            future: data,
            builder: (ctx, snap) {
              if (snap.hasError) return ErrorNotice(friendlyError(snap.error!));
              if (!snap.hasData) return const ContentSkeleton();
              final rows = snap.data!
                  .where(
                    (r) =>
                        (widget.recordId == null || r.id == widget.recordId) &&
                        '${title(r)} ${recordLabels[r.kind]}'
                            .toLowerCase()
                            .contains(query),
                  )
                  .toList();
              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: rows.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final r = rows[i];
                  return Card(
                    child: ListTile(
                      title: Text(title(r)),
                      subtitle: Text(
                        '${recordLabels[r.kind] ?? 'Registo'} · ${r.createdAt.toLocal().toString().substring(0, 10)}',
                      ),
                      onTap: () => view(r),
                      trailing: const Icon(Icons.chevron_right),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    ),
  );
}
