import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/components.dart';
import '../../app/illustrations.dart';
import '../../app/navigation.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/money/money.dart';
import '../foundation/foundation_service.dart';
import '../operations/operation_form.dart';
import 'contact_actions.dart';

const contactTypes = {
  'customer': 'Cliente',
  'supplier': 'Fornecedor',
  'both': 'Cliente e fornecedor',
  'other': 'Outro',
};

Future<bool> editContact(
  BuildContext context,
  FoundationService s, [
  BusinessRecord? r,
]) => operationForm(
  context,
  r == null ? 'Novo contacto' : 'Editar contacto',
  [
    OperationField('name', 'Nome completo', initial: r?.text('name') ?? ''),
    OperationField(
      'phone',
      'Telefone principal',
      initial: r?.text('phone') ?? '',
      optional: true,
      hint: 'Ex.: +258 84 123 4567',
    ),
    OperationField(
      'type',
      'Tipo de contacto',
      initial: r?.text('type') ?? 'customer',
      options: contactTypes,
    ),
    OperationField(
      'alternatePhone',
      'Telefone alternativo',
      initial: r?.text('alternatePhone') ?? '',
      optional: true,
      advanced: true,
    ),
    OperationField(
      'address',
      'Endereço ou localização',
      initial: r?.text('address') ?? '',
      optional: true,
      advanced: true,
    ),
    OperationField(
      'notes',
      'Observações',
      initial: r?.text('notes') ?? '',
      optional: true,
      advanced: true,
    ),
  ],
  (v) async {
    await s.saveContact(
      id: r?.id,
      revision: r?.revision,
      name: v['name']!,
      phone: v['phone']!,
      type: v['type']!,
      notes: v['notes']!,
      address: v['address'],
      alternatePhone: v['alternatePhone'],
    );
  },
);

class ContactsScreen extends ConsumerStatefulWidget {
  const ContactsScreen({super.key, this.type = ''});
  final String type;
  @override
  ConsumerState<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends ConsumerState<ContactsScreen> {
  FoundationService get s => ref.read(foundationProvider);
  late Future<List<BusinessRecord>> data;
  late String type = widget.type.isEmpty ? 'customer' : widget.type;
  String query = '';
  List<BusinessRecord> activity = [];
  Future<List<BusinessRecord>> load() async {
    final contacts = await s.records('contact');
    activity = await s.contactActivity();
    return contacts;
  }

  List<BusinessRecord> debtsFor(String id) => activity
      .where(
        (r) =>
            r.kind == 'debt' &&
            r.text('contact') == id &&
            r.text('direction') == 'receive' &&
            r.number('total') > r.number('paid'),
      )
      .toList();
  bool overdue(BusinessRecord r) {
    final date = DateTime.tryParse(r.text('date')) ?? r.createdAt;
    return DateTime.now().difference(date).inDays > 30;
  }

  Color debtColor(String id) => debtsFor(id).any(overdue)
      ? KadurnoTheme.debt
      : debtsFor(id).isNotEmpty
      ? const Color(0xFFB87D05)
      : KadurnoTheme.success;
  String debtLabel(String id) => debtsFor(id).isEmpty
      ? 'Sem dívida'
      : debtsFor(id).any(overdue)
      ? 'Dívida há mais de 30 dias'
      : 'Pagamento pendente';
  @override
  void initState() {
    super.initState();
    data = load();
  }

  void refresh() {
    if (mounted) setState(() => data = load());
  }

  Future<void> edit([BusinessRecord? r]) async {
    if (await editContact(context, s, r)) refresh();
  }

  Future<void> details(BusinessRecord r) async {
    try {
      final history = await s.contactActivity(r.id);
      final sales = history
          .where((r) => r.kind == 'sale' || r.kind == 'flock_event')
          .toList();
      final debts = history.where((r) => r.kind == 'debt').toList();
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(ctx).height * .72,
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  r.text('name'),
                  style: Theme.of(ctx).textTheme.headlineSmall,
                ),
                Text(contactTypes[r.text('type')] ?? 'Contacto'),
                Text(
                  debtLabel(r.id),
                  style: TextStyle(
                    color: debtColor(r.id),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  r.text('phone').isEmpty ? 'Sem telefone' : r.text('phone'),
                ),
                ContactActions(service: s, phone: r.text('phone')),
                if (r.text('alternatePhone').isNotEmpty) ...[
                  Text('Alternativo: ${r.text('alternatePhone')}'),
                  ContactActions(service: s, phone: r.text('alternatePhone')),
                ],
                if (r.text('address').isNotEmpty) Text(r.text('address')),
                if (r.text('notes').isNotEmpty) Text(r.text('notes')),
                Text(
                  'Registado em ${r.createdAt.toLocal().toString().substring(0, 10)}',
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    edit(r);
                  },
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Editar contacto'),
                ),
                if (s.isAdmin)
                  TextButton.icon(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await context.push('/records?record=${r.id}');
                      refresh();
                    },
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Apagar contacto / ver histórico'),
                  ),
                if (s.can(Capability.sales)) ...[
                  const SizedBox(height: 24),
                  Text(
                    'Histórico de compras',
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                  if (sales.isEmpty)
                    const Text(
                      'Ainda não há compras associadas a este contacto.',
                    ),
                  for (final sale in sales)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.receipt_long_outlined),
                      title: Text(
                        Money(
                          sale.kind == 'sale'
                              ? sale.number('total')
                              : sale.number('value'),
                        ).format(s.business!.currency),
                      ),
                      subtitle: Text(
                        '${sale.kind == 'sale' ? 'Loja' : 'Frangos'} · ${sale.createdAt.toLocal().toString().substring(0, 10)}',
                      ),
                    ),
                  for (final debt in debts)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.account_balance_wallet_outlined,
                        color: debt.number('total') <= debt.number('paid')
                            ? KadurnoTheme.success
                            : overdue(debt)
                            ? KadurnoTheme.debt
                            : KadurnoTheme.orange,
                      ),
                      title: Text(
                        'Dívida: ${Money(debt.number('total') - debt.number('paid')).format(s.business!.currency)}',
                      ),
                      subtitle: Text(debt.text('description')),
                    ),
                  for (final payment in history.where(
                    (r) => r.kind == 'debt_payment',
                  ))
                    ListTile(
                      title: Text(
                        'Pagamento: ${Money(payment.number('value')).format(s.business!.currency)}',
                      ),
                      subtitle: Text(
                        payment.createdAt.toLocal().toString().substring(0, 10),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: const AppMenu(),
    appBar: AppBar(
      leadingWidth: 56,
      leading: const AppNavigationLeading(),
      title: const Text('Contactos'),
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FilledButton.icon(
          onPressed: () => edit(),
          icon: const Icon(Icons.add),
          label: const Text('Novo contacto'),
        ),
      ),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  onChanged: (v) =>
                      setState(() => query = v.trim().toLowerCase()),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    labelText: 'Pesquisar contacto…',
                  ),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    for (final e in const {
                      'customer': 'Clientes',
                      'supplier': 'Fornecedores',
                      'all': 'Todos',
                    }.entries)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(e.value),
                          selected: type == e.key,
                          onSelected: (_) => setState(() => type = e.key),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: FutureBuilder<List<BusinessRecord>>(
                  future: data,
                  builder: (context, snap) {
                    if (snap.hasError) {
                      return ErrorNotice(friendlyError(snap.error!));
                    }
                    if (!snap.hasData) return const ContentSkeleton();
                    final rows =
                        snap.data!
                            .where(
                              (r) =>
                                  (type == 'all' ||
                                      r.text('type') == type ||
                                      r.text('type') == 'both') &&
                                  '${r.text('name')} ${r.text('phone')} ${r.text('alternatePhone')}'
                                      .toLowerCase()
                                      .contains(query),
                            )
                            .toList()
                          ..sort(
                            (a, b) => a
                                .text('name')
                                .toLowerCase()
                                .compareTo(b.text('name').toLowerCase()),
                          );
                    if (rows.isEmpty) {
                      return const SingleChildScrollView(
                        child: EmptyNotice(
                          title: 'Os seus contactos, por perto',
                          message: 'Adicione um contacto ou altere a pesquisa.',
                          icon: Icons.people_outline,
                        ),
                      );
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      itemCount: rows.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        color: Theme.of(context).dividerColor
                            .withValues(alpha: .1),
                      ),
                      itemBuilder: (context, i) {
                        final r = rows[i];
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  onTap: () => details(r),
                                  borderRadius: BorderRadius.circular(12),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                    ),
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 20,
                                          backgroundColor: debtColor(r.id)
                                              .withValues(alpha: .15),
                                          foregroundColor: KadurnoTheme.green,
                                          child: Text(
                                            r
                                                .text('name')
                                                .characters
                                                .first
                                                .toUpperCase(),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                r.text('name'),
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleSmall,
                                              ),
                                              Text(
                                                debtLabel(r.id),
                                                style: TextStyle(
                                                  color: debtColor(r.id),
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                r.text('phone').isEmpty
                                                    ? 'Sem telefone'
                                                    : r.text('phone'),
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: debtColor(r.id),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              if (r.text('phone').isNotEmpty)
                                ContactActions(
                                  service: s,
                                  phone: r.text('phone'),
                                  compact: true,
                                ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
