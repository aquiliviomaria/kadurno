import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/components.dart';
import '../../app/illustrations.dart';
import '../contacts/contact_actions.dart';
import '../../app/navigation.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/money/money.dart';
import '../foundation/foundation_service.dart';
import 'operation_form.dart';

const debtOrigins = {
  'all': 'Todas as origens',
  'shop': 'Loja',
  'poultry': 'Frangos',
  'loan': 'Empréstimos',
  'other': 'Outras',
};

class DebtsScreen extends ConsumerStatefulWidget {
  const DebtsScreen({super.key, this.module});
  final String? module;
  @override
  ConsumerState<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends ConsumerState<DebtsScreen> {
  FoundationService get s => ref.read(foundationProvider);
  late Future<void> loading;
  List<BusinessRecord> debts = [], contacts = [];
  String status = 'all', origin = 'all', search = '';
  bool showFilters = false;
  @override
  void initState() {
    super.initState();
    loading = load();
  }

  Future<void> load() async {
    final source = s;
    final ds = await source.generalDebts(),
        cs = await source.records('contact', allStores: true);
    if (mounted) {
      debts = widget.module == null
          ? ds
          : ds
                .where(
                  (r) =>
                      r.text('origin') == widget.module &&
                      r.storeId == s.selectedEstablishmentId,
                )
                .toList();
      contacts = cs;
    }
  }

  void refresh() {
    if (mounted) {
      setState(() {
        loading = load();
      });
    }
  }

  String money(int n) => Money(n).format(s.business!.currency);
  String today() => DateTime.now().toIso8601String().substring(0, 10);
  bool overdue(BusinessRecord r) =>
      r.number('paid') < r.number('total') &&
      r.text('due').isNotEmpty &&
      r.text('due').compareTo(today()) < 0;
  BusinessRecord? person(BusinessRecord r) =>
      contacts.where((c) => c.id == r.text('contact')).firstOrNull;
  void openOrigin(BusinessRecord r) {
    final prefix = switch (r.text('origin')) {
      'shop' => '/shop',
      'poultry' => '/poultry',
      _ => '',
    };
    openSection(context, '$prefix/debt/${r.id}');
  }

  Future<void> newDebt() async {
    if (await operationForm(
          context,
          'Registar dívida existente',
          [
            OperationField(
              'contact',
              'Cliente',
              initial: '',
              options: {
                '': 'Escolher',
                for (final c in contacts) c.id: c.text('name'),
              },
            ),
            OperationField(
              'origin',
              'Origem',
              initial: widget.module ?? 'other',
              options: widget.module == null
                  ? {'shop': 'Loja', 'poultry': 'Frangos', 'other': 'Outra'}
                  : {
                      widget.module!: widget.module == 'shop'
                          ? 'Loja'
                          : 'Frangos',
                    },
            ),
            const OperationField(
              'direction',
              'Quem deve?',
              initial: 'receive',
              options: {
                'receive': 'Devem-me dinheiro',
                'pay': 'Eu devo dinheiro',
              },
            ),
            const OperationField('description', 'Descrição'),
            const OperationField('total', 'Valor total'),
            const OperationField('paid', 'Já foi pago', initial: '0'),
            OperationField('date', 'Data do registo', initial: today()),
            const OperationField(
              'due',
              'Data prevista (opcional)',
              optional: true,
            ),
            const OperationField(
              'notes',
              'Observações (opcional)',
              optional: true,
            ),
          ],
          (v) async {
            await s.registerDebt(
              contact: v['contact']!,
              description: v['description']!,
              total: Money.parse(v['total']!).minor,
              paid: Money.parse(v['paid']!).minor,
              origin: v['origin']!,
              direction: v['direction']!,
              date: v['date']!,
              due: v['due']!,
              notes: v['notes']!,
            );
          },
          explanation: 'Use para uma dívida anterior. Estes valores não criam novamente vendas nem entradas de dinheiro. Para uma venda nova, use Vendas.',
        ) &&
        mounted) {
      refresh();
    }
  }

  Future<void> contact() async {
    if (await operationForm(
          context,
          'Novo contacto',
          const [
            OperationField('name', 'Nome'),
            OperationField('phone', 'Contacto (opcional)', optional: true),
          ],
          (v) async {
            await s.saveContact(name: v['name']!, phone: v['phone']!);
          },
        ) &&
        mounted) {
      refresh();
    }
  }

  Future<void> loan() async {
    if (await operationForm(
          context,
          'Emprestar dinheiro',
          [
            OperationField(
              'contact',
              'Pessoa',
              initial: '',
              options: {
                '': 'Escolher',
                for (final c in contacts) c.id: c.text('name'),
              },
            ),
            const OperationField('value', 'Valor emprestado'),
            const OperationField('description', 'Descrição'),
            const OperationField(
              'method',
              'Forma de pagamento',
              initial: 'cash',
              options: paymentMethods,
            ),
            const OperationField(
              'due',
              'Data prevista (opcional)',
              optional: true,
            ),
          ],
          (v) async {
            await s.financeEntry(
              kind: 'loan',
              value: Money.parse(v['value']!).minor,
              description: v['description']!,
              contact: v['contact']!,
              method: v['method']!,
              due: v['due']!,
            );
          },
          explanation: 'Este valor sai do dinheiro disponível e cria uma dívida. Não é uma despesa operacional.',
        ) &&
        mounted) {
      refresh();
    }
  }

  Future<void> pay(BusinessRecord r) async {
    if (await operationForm(
          context,
          'Registar pagamento',
          [
            OperationField(
              'value',
              'Valor',
              initial: Money(r.number('total') - r.number('paid'))
                  .format('')
                  .trim(),
            ),
            const OperationField(
              'method',
              'Forma de pagamento',
              initial: 'cash',
              options: paymentMethods,
            ),
            OperationField('date', 'Data do pagamento', initial: today()),
          ],
          (v) async {
            await s.payDebt(
              r.id,
              Money.parse(v['value']!).minor,
              method: v['method']!,
              date: v['date']!,
            );
          },
        ) &&
        mounted) {
      refresh();
    }
  }

  Future<void> history(BusinessRecord r) async {
    try {
      final payments = await s.debtHistory(r.id);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          icon: const DialogEmblem(
            Icons.account_balance_wallet_rounded,
            color: Color(0xFF8043EA),
          ),
          title: const Text('Histórico de pagamentos'),
          content: SizedBox(
            width: 500,
            child: ListView(
              shrinkWrap: true,
              children: [
                Text(
                  'Inicialmente pago: ${money(r.number('paid') - payments.fold<int>(0, (n, p) => n + p.number('value')))}',
                ),
                for (final p in payments)
                  ListTile(
                    title: Text(money(p.number('value'))),
                    subtitle: Text(
                      '${p.text('date').isEmpty ? p.createdAt.toLocal().toString().substring(0, 10) : p.text('date')} · ${paymentMethods[p.text('method')]}\n${p.text('user')}',
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Fechar'),
            ),
          ],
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
      title: Text(switch (widget.module) {
        'shop' => 'Dívidas da Loja',
        'poultry' => 'Dívidas de Frangos',
        _ => 'Dívidas Gerais',
      }),
      actions: [
        IconButton(
          tooltip: 'Actualizar',
          onPressed: refresh,
          icon: const Icon(Icons.refresh_rounded),
        ),
        IconButton(
          tooltip: 'Pesquisar e filtrar',
          onPressed: () => setState(() => showFilters = !showFilters),
          icon: const Icon(Icons.filter_list_rounded),
        ),
      ],
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FilledButton.icon(
          onPressed: newDebt,
          icon: const Icon(Icons.add),
          label: const Text('Nova dívida'),
        ),
      ),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 850),
          child: FutureBuilder<void>(
            future: loading,
            builder: (context, snap) {
              if (snap.hasError) {
                return Center(child: ErrorNotice(friendlyError(snap.error!)));
              }
              if (snap.connectionState != ConnectionState.done) {
                return const ContentSkeleton();
              }
              final visible = debts.where(
                (r) =>
                    (origin == 'all' ||
                        (origin == 'loan'
                            ? r.data['loan'] == true
                            : origin == r.text('origin'))) &&
                    '${person(r)?.text('name')} ${r.text('description')}'
                        .toLowerCase()
                        .contains(search) &&
                    switch (status) {
                      'pending' => r.number('paid') < r.number('total'),
                      'partial' =>
                        r.number('paid') > 0 &&
                            r.number('paid') < r.number('total'),
                      'paid' => r.number('paid') >= r.number('total'),
                      'overdue' => overdue(r),
                      _ => true,
                    },
              );
              int balance(String direction) => debts
                  .where((r) => r.text('direction') == direction)
                  .fold(0, (n, r) => n + r.number('total') - r.number('paid'));
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECE3FF),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        const IllustratedIcon('debt', size: 52),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Saldo por receber',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF6039A2),
                                ),
                              ),
                              Text(
                                money(balance('receive')),
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall,
                              ),
                              Text(
                                'Por pagar: ${money(balance('pay'))}',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (showFilters) ...[
                    TextField(
                      onChanged: (v) =>
                          setState(() => search = v.toLowerCase()),
                      decoration: const InputDecoration(
                        labelText: 'Procurar pessoa ou dívida',
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        if (widget.module == null)
                          TextButton(
                            onPressed: loan,
                            child: const Text('Empréstimo'),
                          ),
                        TextButton(
                          onPressed: contact,
                          child: const Text('Novo contacto'),
                        ),
                      ],
                    ),
                  ],
                  if (widget.module == null)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final e in debtOrigins.entries)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(e.key == 'all' ? 'Todas' : e.value),
                                selected: origin == e.key,
                                onSelected: (_) =>
                                    setState(() => origin = e.key),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (showFilters)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final e in const {
                          'all': 'Todas',
                          'pending': 'Por pagar',
                          'partial': 'Parciais',
                          'paid': 'Pagas',
                          'overdue': 'Vencidas',
                        }.entries)
                          ChoiceChip(
                            label: Text(e.value),
                            selected: status == e.key,
                            onSelected: (_) => setState(() => status = e.key),
                          ),
                      ],
                    ),
                  const SizedBox(height: 12),
                  if (visible.isEmpty)
                    const EmptyNotice(
                      title: 'Nenhuma dívida neste filtro.',
                      message: 'Os pagamentos e saldos aparecerão aqui.',
                      icon: Icons.account_balance_wallet_outlined,
                    ),
                  for (final r in visible)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        elevation: 0,
                        color: Colors.transparent,
                        child: ExpansionTile(
                          tilePadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                          childrenPadding: const EdgeInsets.all(16),
                          leading: CircleAvatar(
                            radius: 21,
                            backgroundColor: const Color(0xFFE5DBCF),
                            foregroundColor: KadurnoTheme.green,
                            child: Text(
                              (person(r)?.text('name') ?? 'C').characters.first
                                  .toUpperCase(),
                            ),
                          ),
                          title: Text(
                            person(r)?.text('name') ?? 'Contacto',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.data['loan'] == true
                                    ? 'Empréstimo'
                                    : debtOrigins[r.text('origin')] ?? 'Outra',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: KadurnoTheme.green,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                r.createdAt.toLocal().toString().substring(
                                  0,
                                  10,
                                ),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF556080),
                                ),
                              ),
                            ],
                          ),
                          trailing: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                money(r.number('total') - r.number('paid')),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      (r.number('paid') >= r.number('total')
                                              ? KadurnoTheme.success
                                              : r.number('paid') > 0
                                              ? KadurnoTheme.orange
                                              : KadurnoTheme.debt)
                                          .withValues(alpha: .13),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  r.number('paid') >= r.number('total')
                                      ? 'Pago'
                                      : overdue(r)
                                      ? 'Vencida'
                                      : r.number('paid') > 0
                                      ? 'Parcial'
                                      : 'Pendente',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: r.number('paid') >= r.number('total')
                                        ? KadurnoTheme.success
                                        : r.number('paid') > 0
                                        ? const Color(0xFFA45B00)
                                        : KadurnoTheme.debt,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          children: [
                            Text(r.text('description')),
                            Text(
                              '${r.text('direction') == 'receive' ? 'Por receber' : 'Por pagar'}: ${money(r.number('total') - r.number('paid'))}',
                            ),
                            Text(
                              'Total: ${money(r.number('total'))} · Pago: ${money(r.number('paid'))}',
                            ),
                            Text(
                              r.text('due').isEmpty
                                  ? 'Sem data combinada'
                                  : 'Até ${r.text('due')}',
                            ),
                            if (r.text('notes').isNotEmpty)
                              Text(r.text('notes')),
                            if (person(r)?.text('phone').isNotEmpty == true)
                              ContactActions(
                                service: s,
                                phone: person(r)!.text('phone'),
                                message: r.text('direction') == 'receive'
                                    ? 'Olá, ${person(r)!.text('name')}. Gostaríamos de lembrar que tens um saldo pendente de ${money(r.number('total') - r.number('paid'))}. Obrigado pela preferência!'
                                    : '',
                              ),
                            Wrap(
                              spacing: 8,
                              children: [
                                if (r.number('paid') < r.number('total'))
                                  FilledButton.tonal(
                                    onPressed: () => pay(r),
                                    child: const Text('Registar pagamento'),
                                  ),
                                TextButton.icon(
                                  onPressed: () => openOrigin(r),
                                  icon: const Icon(Icons.open_in_new),
                                  label: const Text('Abrir origem'),
                                ),
                                TextButton(
                                  onPressed: () => history(r),
                                  child: const Text('Histórico'),
                                ),
                              ],
                            ),
                          ],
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
