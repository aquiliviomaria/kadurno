import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/components.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../app/providers.dart';
import '../../core/money/money.dart';
import '../foundation/foundation_service.dart';
import 'operation_form.dart';
import '../data/receipt.dart';

const operationTitles = {
  'stock': 'Compras e quantidades',
  'contacts': 'Clientes e fornecedores',
  'finance': 'Dinheiro e despesas',
  'debts': 'Dívidas',
  'cash': 'Caixa',
  'poultry': 'Criação de frangos',
  'resources': 'Rações e medicamentos',
  'tasks': 'Rotinas e equipamentos',
  'reports': 'Resultados',
  'sales_history': 'Vendas registadas',
};
const flockKinds = {
  'count': 'Contagem antes da venda',
  'death': 'Frangos que morreram',
  'feed': 'Dar ração',
  'treatment': 'Dar medicamento',
  'cost': 'Outro custo do lote',
  'sale': 'Vender frangos',
  'other_out': 'Outras saídas',
  'weight': 'Pesar alguns frangos',
  'close': 'Fechar lote',
};
const financeKinds = {
  'expense': 'Despesa',
  'income': 'Outro dinheiro recebido',
  'owner_in': 'Dinheiro que pus no negócio',
  'owner_out': 'Dinheiro que tirei para mim',
  'loan': 'Dinheiro emprestado a alguém',
  'xitique_out': 'Contribuição no xitique',
  'xitique_in': 'Recebimento do xitique',
};
String signedMoney(int value, String currency) =>
    '${value < 0 ? '-' : ''}${Money(value.abs()).format(currency)}';
String today() => DateTime.now().toIso8601String().substring(0, 10);

class OperationsScreen extends ConsumerStatefulWidget {
  const OperationsScreen({super.key, required this.section});
  final String section;
  @override
  ConsumerState<OperationsScreen> createState() => _OperationsScreenState();
}

class _OperationsScreenState extends ConsumerState<OperationsScreen> {
  FoundationService get service => ref.read(foundationProvider);
  String get currency => service.business!.currency;
  String money(int v) => signedMoney(v, currency);
  late Future<void> loading;
  List<Json> stocks = [];
  List<BusinessRecord> rows = [], contacts = [], extras = [], metadata = [];
  Json report = {};
  String filter = '';
  String debtFilter = 'all';
  DateTime? from, to;
  bool consolidated = false;
  @override
  void initState() {
    super.initState();
    loading = load();
  }

  Future<void> load() async {
    contacts = await service.records('contact');
    switch (widget.section) {
      case 'stock':
        stocks = await service.stock();
        metadata = await service.records('product_meta');
      case 'contacts':
        rows = contacts;
      case 'finance':
        rows = await service.records('finance_entry');
        extras = [
          ...await service.records('xitique'),
          ...await service.records('recurring'),
        ];
      case 'debts':
        rows = await service.records('debt');
      case 'cash':
        rows = await service.records('cash_session');
      case 'poultry':
        rows = await service.records('flock');
        extras = await service.records('resource');
      case 'resources':
        rows = await service.records('resource');
        stocks = await service.stock();
      case 'tasks':
        rows = [
          ...await service.records('task'),
          ...await service.records('equipment'),
        ];
      case 'reports':
        report = await service.report(
          from: from,
          to: to,
          allStores: consolidated,
        );
      case 'sales_history':
        rows = await service.records('sale');
    }
  }

  void reload() {
    if (mounted) {
      setState(() {
        loading = load();
      });
    }
  }

  Future<void> attempt(Future<void> Function() action) async {
    try {
      await action();
      if (mounted) reload();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  Future<void> form(
    String title,
    List<OperationField> fields,
    Future<void> Function(Map<String, String>) save, {
    String? explanation,
  }) async {
    if (await operationForm(
      context,
      title,
      fields,
      save,
      explanation: explanation,
    )) {
      reload();
    }
  }

  OperationField contactField({String initial = ''}) => OperationField(
    'contact',
    'Pessoa (obrigatória se ficar dívida)',
    initial: initial,
    optional: true,
    options: {
      '': 'Sem pessoa associada',
      for (final c in contacts) c.id: c.text('name'),
    },
  );
  OperationField get methodField => const OperationField(
    'method',
    'Forma de pagamento',
    initial: 'cash',
    options: paymentMethods,
  );
  OperationField get dueField => const OperationField(
    'due',
    'Data prevista de pagamento (opcional)',
    optional: true,
    hint: 'AAAA-MM-DD',
  );
  int cash(Map<String, String> v, String key) => Money.parse(v[key]!).minor;
  String person(String id) =>
      contacts.where((c) => c.id == id).firstOrNull?.text('name') ??
      'Sem contacto';
  Future<void> editContact([BusinessRecord? r]) => form(
    r == null ? 'Novo contacto' : 'Editar contacto',
    [
      OperationField('name', 'Nome', initial: r?.text('name') ?? ''),
      OperationField(
        'phone',
        'Telefone (opcional)',
        initial: r?.text('phone') ?? '',
        optional: true,
      ),
      OperationField(
        'type',
        'Tipo',
        initial: r?.text('type') ?? 'customer',
        options: const {
          'customer': 'Cliente',
          'supplier': 'Fornecedor',
          'both': 'Cliente e fornecedor',
        },
      ),
      OperationField(
        'notes',
        'Notas (opcional)',
        initial: r?.text('notes') ?? '',
        optional: true,
      ),
    ],
    (v) async {
      await service.saveContact(
        id: r?.id,
        revision: r?.revision,
        name: v['name']!,
        phone: v['phone']!,
        type: v['type']!,
        notes: v['notes']!,
      );
    },
  );
  Future<void> purchase(Json p) => form(
    'Comprar · ${p['name']}',
    [
      const OperationField('packs', 'Número de embalagens', initial: '1'),
      OperationField(
        'size',
        'Quantidade por embalagem (${productUnits[p['unit']]})',
        initial: '1',
        hint: 'Exemplo: 2 sacos de 25 kg → 2 embalagens e 25 por embalagem.',
      ),
      const OperationField('total', 'Custo total da compra'),
      const OperationField(
        'paid',
        'Valor pago agora',
        hint: '0 se ficar tudo por pagar.',
      ),
      contactField(),
      dueField,
      methodField,
      const OperationField(
        'expires',
        'Validade (opcional)',
        optional: true,
        hint: 'AAAA-MM-DD',
      ),
      const OperationField(
        'batch',
        'Código do lote na embalagem (opcional)',
        optional: true,
      ),
    ],
    (v) async {
      final count = int.parse(v['packs']!);
      if (count <= 0) {
        throw const FormatException('Número de embalagens inválido.');
      }
      await service.purchase(
        productId: p['id'] as String,
        quantity: quantity(v['size']!) * count,
        total: cash(v, 'total'),
        paid: cash(v, 'paid'),
        supplier: v['contact']!,
        due: v['due']!,
        method: v['method']!,
        expires: v['expires']!,
        batch: v['batch']!,
      );
    },
  );
  Future<void> adjust(Json p) => form(
    'Acertar quantidade · ${p['name']}',
    [
      const OperationField(
        'kind',
        'Motivo da saída ou acerto',
        initial: 'count',
        options: {
          'count': 'Contar o que tenho',
          'loss': 'Perda / produto estragado',
          'family': 'Consumo da família',
        },
      ),
      const OperationField(
        'quantity',
        'Quantidade',
        hint: 'Na contagem: total encontrado. Nas saídas: quantidade retirada.',
      ),
      const OperationField('reason', 'Descrição do motivo'),
    ],
    (v) async {
      await service.adjustStock(
        productId: p['id'] as String,
        quantity: quantity(v['quantity']!),
        kind: v['kind']!,
        reason: v['reason']!,
      );
    },
  );
  Future<void> finance() => form(
    'Registar movimento',
    [
      const OperationField(
        'kind',
        'Movimento',
        initial: 'expense',
        options: financeKinds,
      ),
      const OperationField('description', 'Descrição'),
      const OperationField('value', 'Valor'),
      const OperationField(
        'category',
        'Tipo de despesa',
        initial: 'variable',
        options: expenseTypes,
      ),
      methodField,
      contactField(),
      dueField,
      OperationField(
        'group',
        'Grupo de xitique',
        initial: '',
        optional: true,
        options: {
          '': 'Não se aplica',
          for (final r in extras.where((r) => r.kind == 'xitique'))
            r.id: r.text('name'),
        },
      ),
    ],
    (v) async {
      await service.financeEntry(
        kind: v['kind']!,
        value: cash(v, 'value'),
        description: v['description']!,
        category: v['category']!,
        method: v['method']!,
        contact: v['contact']!,
        due: v['due']!,
        group: v['group']!,
      );
    },
  );
  Future<void> reusable(String kind, [BusinessRecord? r]) {
    final titles = {
      'resource': 'Ração / medicamento',
      'task': 'Rotina',
      'equipment': 'Equipamento',
      'xitique': 'Grupo de xitique',
      'recurring': 'Despesa recorrente',
    };
    return form(
      titles[kind]!,
      [
        OperationField('name', 'Nome', initial: r?.text('name') ?? ''),
        OperationField(
          'notes',
          'Notas / instruções (opcional)',
          initial: r?.text('notes') ?? '',
          optional: true,
        ),
        if (kind == 'resource') ...[
          OperationField(
            'type',
            'Tipo',
            initial: r?.text('type') ?? 'feed',
            options: const {'feed': 'Ração', 'treatment': 'Medicamento'},
          ),
          OperationField(
            'brand',
            'Marca (opcional)',
            initial: r?.text('brand') ?? '',
            optional: true,
          ),
          OperationField(
            'product',
            'Produto guardado',
            initial: r?.text('product') ?? '',
            options: {
              '': 'Seleccione o produto',
              for (final p in stocks) p['id'] as String: p['name'] as String,
            },
          ),
        ],
        if (kind == 'equipment')
          OperationField(
            'count',
            'Quantidade',
            initial: '${r?.number('count') ?? 1}',
          ),
        if (kind == 'task' || kind == 'recurring') ...[
          OperationField(
            'due',
            'Próxima data',
            initial: r?.text('due') ?? today(),
          ),
          OperationField(
            'everyDays',
            'Repetir a cada quantos dias',
            initial: '${r?.number('everyDays') ?? (kind == 'task' ? 1 : 30)}',
            hint: kind == 'task' ? '0 = uma única vez.' : null,
          ),
        ],
        if (kind == 'task')
          OperationField(
            'period',
            'Hora / período',
            initial: r?.text('period') ?? 'Manhã',
            hint: 'Exemplo: 07:00 e 17:00; verificar água e ração.',
          ),
        if (kind == 'recurring')
          OperationField(
            'value',
            'Valor',
            initial: r == null
                ? ''
                : Money(r.number('value')).format('').trim(),
          ),
      ],
      (v) async {
        await service.saveReusable(
          kind,
          {
            ...r?.data ?? {},
            ...v,
            if (kind == 'equipment') 'count': int.parse(v['count']!),
            if (kind == 'recurring') 'value': cash(v, 'value'),
            if (kind == 'task' || kind == 'recurring')
              'everyDays': int.parse(v['everyDays']!),
          },
          id: r?.id,
          revision: r?.revision,
        );
      },
      explanation: kind == 'resource'
          ? 'Adicione o produto em Produtos e registe a compra em Compras. Depois pode usá-lo na criação de frangos.'
          : null,
    );
  }

  Future<void> createFlock() => form(
    'Novo lote de frangos',
    [
      const OperationField('name', 'Nome do lote'),
      const OperationField('birds', 'Número inicial de pintos'),
      const OperationField('cost', 'Custo total dos pintos'),
      const OperationField(
        'paid',
        'Valor pago agora (opcional)',
        optional: true,
        hint: 'Vazio = pago por inteiro. 0 = tudo por pagar.',
      ),
      methodField,
      dueField,
      OperationField('start', 'Data de entrada', initial: today()),
      const OperationField('breed', 'Raça / origem (opcional)', optional: true),
      contactField(),
    ],
    (v) async {
      await service.createFlock(
        name: v['name']!,
        birds: int.parse(v['birds']!),
        cost: cash(v, 'cost'),
        paid: v['paid']!.isEmpty ? null : cash(v, 'paid'),
        method: v['method']!,
        due: v['due']!,
        start: v['start']!,
        breed: v['breed']!,
        supplier: v['contact']!,
      );
    },
  );
  Future<void> flockAction(BusinessRecord r, String kind) => form(
    '${flockKinds[kind]} · ${r.text('name')}',
    [
      if (['death', 'sale', 'other_out', 'count'].contains(kind))
        OperationField(
          'count',
          'Número de aves',
          initial: kind == 'count' ? '${r.number('alive')}' : '',
        ),
      if (kind == 'sale' || kind == 'cost')
        const OperationField('value', 'Valor total'),
      if (kind == 'sale') ...[
        const OperationField('paid', 'Valor recebido agora'),
        methodField,
        contactField(),
        dueField,
      ],
      if (kind == 'feed' || kind == 'treatment') ...[
        OperationField(
          'resource',
          'Recurso registado',
          initial: '',
          options: {
            '': 'Seleccione',
            for (final e in extras.where((e) => e.text('type') == kind))
              e.id: '${e.text('name')} · ${e.text('brand')}',
          },
        ),
        const OperationField('qty', 'Quantidade usada'),
      ],
      if (kind == 'weight') const OperationField('qty', 'Peso da amostra (kg)'),
      OperationField('date', 'Data do acontecimento', initial: today()),
      const OperationField('note', 'Observações (opcional)', optional: true),
    ],
    (v) async {
      await service.flockEvent(
        r.id,
        kind: kind,
        count: int.parse(v['count'] ?? '0'),
        value: v.containsKey('value') ? cash(v, 'value') : 0,
        paid: v.containsKey('paid') ? cash(v, 'paid') : 0,
        qty: v.containsKey('qty') ? quantity(v['qty']!) : 0,
        resource: v['resource'] ?? '',
        note: v['note']!,
        date: v['date']!,
        contact: v['contact'] ?? '',
        due: v['due'] ?? '',
        method: v['method'] ?? 'cash',
      );
    },
    explanation: kind == 'close'
        ? 'O lote fica no histórico e só pode ser fechado quando todas as aves tiverem um destino registado.'
        : null,
  );
  Future<void> history(BusinessRecord flock) async {
    final events = (await service.records('flock_event'))
        .where((e) => e.text('flock') == flock.id)
        .toList();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Histórico · ${flock.text('name')}'),
        content: SizedBox(
          width: 560,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final e in events)
                ListTile(
                  title: Text(flockKinds[e.text('kind')] ?? e.text('kind')),
                  subtitle: Text(
                    '${e.text('date')} · ${e.number('count')} aves · ${quantityText(e.number('quantity'))}\n${e.text('note')}\nCusto: ${money(e.number('cost'))} · Valor: ${money(e.number('value'))}',
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }

  Future<void> saleReturn(BusinessRecord r) async {
    final lines = (r.data['lines'] as List).map(
      (e) => Map<String, dynamic>.from(e as Map),
    );
    await form(
      'Devolver produtos',
      [
        OperationField(
          'product',
          'Produto',
          initial: '',
          options: {
            '': 'Seleccione',
            for (final l in lines)
              l['product'] as String:
                  '${l['name']} · ${quantityText(amount(l, 'quantity') - amount(l, 'returned'))} por devolver',
          },
        ),
        const OperationField('qty', 'Quantidade devolvida'),
        const OperationField('reason', 'Motivo'),
        const OperationField(
          'restock',
          'Estado do produto',
          initial: 'yes',
          options: {
            'yes': 'Pode voltar a ser vendido',
            'no': 'Não pode ser vendido novamente',
          },
        ),
      ],
      (v) async {
        await service.returnSale(
          r.id,
          v['product']!,
          quantity(v['qty']!),
          v['reason']!,
          restock: v['restock'] == 'yes',
        );
      },
      explanation: 'A devolução abate primeiro a dívida ainda por pagar. O restante é reembolsado na forma de pagamento da venda.',
    );
  }

  Widget button(
    String title,
    VoidCallback action, {
    IconData icon = Icons.add,
  }) => FilledButton.tonalIcon(
    onPressed: action,
    icon: Icon(icon),
    label: Text(title),
  );
  List<Widget> get actions => switch (widget.section) {
    'contacts' => [button('Novo contacto', () => editContact())],
    'finance' => [
      button('Movimento', finance),
      button('Xitique', () => reusable('xitique')),
      button('Despesa recorrente', () => reusable('recurring')),
    ],
    'cash' => [
      button(
        'Abrir caixa',
        () => form(
          'Abrir caixa',
          const [OperationField('opening', 'Dinheiro inicial na gaveta')],
          (v) async {
            await service.openCash(cash(v, 'opening'));
          },
        ),
      ),
    ],
    'poultry' => [button('Novo lote', createFlock)],
    'resources' => [button('Novo recurso', () => reusable('resource'))],
    'tasks' => [
      button('Nova rotina', () => reusable('task')),
      button('Equipamento', () => reusable('equipment')),
    ],
    'reports' => [
      button('Escolher período', () async {
        final range = await showDateRangePicker(
          context: context,
          firstDate: DateTime(2000),
          lastDate: DateTime.now().add(const Duration(days: 1)),
        );
        if (range != null) {
          from = range.start;
          to = range.end.add(const Duration(days: 1));
          reload();
        }
      }, icon: Icons.date_range),
      FilterChip(
        label: const Text('Todas as lojas'),
        selected: consolidated,
        onSelected: (v) {
          consolidated = v;
          reload();
        },
      ),
    ],
    _ => [],
  };
  Widget row(
    String title,
    String subtitle, {
    List<Widget> actions = const [],
    Widget? details,
    IconData icon = Icons.receipt_long_outlined,
    Color? color,
    String? status,
  }) => Card(
    color: color?.withValues(alpha: .07),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(icon, color: color),
            title: Text(title),
            subtitle: Text(subtitle),
          ),
          if (status != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                status,
                style: TextStyle(color: color, fontWeight: FontWeight.bold),
              ),
            ),
          ?details,
          if (actions.isNotEmpty)
            Wrap(spacing: 8, runSpacing: 8, children: actions),
        ],
      ),
    ),
  );
  List<Widget> content() {
    if (widget.section == 'stock') {
      return [
        const Text(
          'Registe o que comprou para saber quanto ainda pode vender.',
        ),
        for (final p in stocks.where(
          (p) => label(p, 'name').toLowerCase().contains(filter),
        ))
          row(
            label(p, 'name'),
            '${quantityText(amount(p, 'quantity'))} ${productUnits[p['unit']]} · Valor dos produtos: ${money(amount(p, 'value_minor'))}',
            icon: Icons.inventory_2_outlined,
            details: Builder(
              builder: (_) {
                final min =
                    metadata
                        .where((r) => r.text('product') == p['id'])
                        .firstOrNull
                        ?.number('minimum') ??
                    0;
                final expiry = DateTime.tryParse(label(p, 'expires'));
                final warnings = [
                  if (amount(p, 'quantity') == 0) 'Acabou',
                  if (amount(p, 'quantity') > 0 && amount(p, 'quantity') <= min)
                    'Está a acabar',
                  if (expiry != null &&
                      expiry.isBefore(
                        DateTime.now().add(const Duration(days: 8)),
                      ))
                    'Verificar validade: ${p['expires']}',
                ];
                return Text(
                  warnings.join(' · '),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                );
              },
            ),
            actions: service.can(Capability.inventory)
                ? [
                    button('Compra / entrada', () => purchase(p)),
                    button('Contagem / saída', () => adjust(p)),
                  ]
                : [],
          ),
      ];
    }
    if (widget.section == 'reports') {
      return [
        Text(
          from == null
              ? 'Todas as operações'
              : '${from!.toString().substring(0, 10)} a ${to!.subtract(const Duration(days: 1)).toString().substring(0, 10)}',
        ),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final entry in {
              'revenue': 'Receitas',
              'cogs': 'Custo do vendido',
              'expense': 'Despesas e perdas',
              'profit': 'Lucro / prejuízo',
              'cash': 'Entradas menos saídas',
              'receive': 'Por receber agora',
              'pay': 'Por pagar agora',
              'stockValue': 'Produtos disponíveis',
            }.entries)
              SizedBox(
                width: 240,
                child: row(
                  entry.value,
                  money(amount(report, entry.key)),
                  color:
                      const [
                        'expense',
                        'cogs',
                        'receive',
                        'pay',
                      ].contains(entry.key)
                      ? (amount(report, entry.key) == 0
                            ? KadurnoTheme.success
                            : KadurnoTheme.debt)
                      : amount(report, entry.key) < 0
                      ? KadurnoTheme.debt
                      : KadurnoTheme.success,
                ),
              ),
          ],
        ),
        const Text(
          'Lucro é o que sobra das vendas depois do custo dos produtos e dos gastos. Os produtos disponíveis e as dívidas mostram os valores de hoje.',
        ),
        for (final p in (report['products'] as List? ?? []))
          row(
            'Mais vendidos · ${p['name']}',
            '${quantityText(amount(p as Json, 'quantity'))} ${productUnits[p['unit']]} · ${money(amount(p, 'revenue'))}',
          ),
        for (final u in (report['users'] as List? ?? []))
          row(
            'Vendas por pessoa · ${u['name']}',
            money(amount(u as Json, 'revenue')),
          ),
        for (final m in (report['months'] as List? ?? []))
          row(
            label(m as Json, 'month'),
            'Receitas: ${money(amount(m, 'revenue'))} · Resultado: ${money(amount(m, 'revenue') - amount(m, 'cogs') - amount(m, 'expense'))}',
          ),
      ];
    }
    final visible = rows.where(
      (r) =>
          (widget.section != 'debts' ||
              debtFilter == 'all' ||
              (debtFilter == 'paid'
                  ? r.number('paid') >= r.number('total')
                  : r.number('paid') < r.number('total'))) &&
          '${r.text('name')} ${r.text('description')} ${person(r.text('contact'))}'
              .toLowerCase()
              .contains(filter),
    );
    return [
      if (visible.isEmpty)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text('Ainda não existem registos nesta área.'),
        ),
      for (final r in visible)
        switch (widget.section) {
          'contacts' => row(
            r.text('name'),
            '${r.text('phone')}\n${r.text('notes')}',
            actions: [
              button('Editar', () => editContact(r), icon: Icons.edit_outlined),
            ],
          ),
          'finance' => row(
            color:
                const [
                  'income',
                  'owner_in',
                  'xitique_in',
                ].contains(r.text('kind'))
                ? KadurnoTheme.success
                : KadurnoTheme.debt,
            status:
                const [
                  'income',
                  'owner_in',
                  'xitique_in',
                ].contains(r.text('kind'))
                ? 'Entrou'
                : 'Saiu',
            financeKinds[r.text('kind')] ?? r.text('kind'),
            '${r.text('description')} · ${money(r.number('value'))}\n${r.createdAt.toLocal().toString().substring(0, 16)}',
          ),
          'debts' => row(
            person(r.text('contact')),
            color: r.number('paid') >= r.number('total')
                ? KadurnoTheme.success
                : KadurnoTheme.debt,
            icon: r.number('paid') >= r.number('total')
                ? Icons.check_circle
                : Icons.schedule,
            status: r.number('paid') >= r.number('total')
                ? 'Pago'
                : r.number('paid') > 0
                ? 'Pago em parte · Falta pagar'
                : 'Falta pagar',
            '${r.text('direction') == 'receive' ? 'Por receber' : 'Por pagar'}: ${money(r.number('total') - r.number('paid'))}\n${r.text('description')}\n${r.text('due').isEmpty ? 'Sem data combinada' : 'Até ${r.text('due')}'}',
            actions: [
              if (r.number('paid') < r.number('total'))
                button(
                  'Registar pagamento',
                  () => form(
                    'Pagamento · ${person(r.text('contact'))}',
                    [
                      OperationField(
                        'value',
                        'Valor',
                        initial: Money(r.number('total') - r.number('paid'))
                            .format('')
                            .trim(),
                      ),
                      methodField,
                    ],
                    (v) async {
                      await service.payDebt(
                        r.id,
                        cash(v, 'value'),
                        method: v['method']!,
                      );
                    },
                  ),
                ),
            ],
          ),
          'cash' => row(
            r.data['closed'] == true ? 'Caixa fechado' : 'Caixa aberto',
            '${r.createdAt.toLocal().toString().substring(0, 16)} · Abertura: ${money(r.number('opening'))}${r.data['closed'] == true ? '\nEsperado: ${money(r.number('expected'))} · Contado: ${money(r.number('counted'))}\nDiferença: ${money(r.number('difference'))} · ${r.text('reason')}' : ''}',
            actions: [
              if (r.data['closed'] != true)
                button(
                  'Fechar caixa',
                  () => form(
                    'Conferir e fechar caixa',
                    const [
                      OperationField('counted', 'Dinheiro contado na gaveta'),
                      OperationField(
                        'reason',
                        'Motivo da diferença (se houver)',
                        optional: true,
                      ),
                    ],
                    (v) async {
                      await service.closeCash(
                        r.id,
                        cash(v, 'counted'),
                        v['reason']!,
                      );
                    },
                    explanation: 'Conte apenas dinheiro físico. M-Pesa, e-Mola e transferências não fazem parte da gaveta.',
                  ),
                ),
            ],
          ),
          'poultry' => row(
            r.text('name'),
            '${r.number('alive')} aves · ${r.number('dead')} mortes · ${r.number('sold')} vendidas\nCusto acumulado: ${money(r.number('cost'))} · Vendas: ${money(r.number('revenue'))}\nResultado realizado: ${money(r.number('revenue') - r.number('cost') + r.number('value'))}\n${r.data['closed'] == true ? 'Lote fechado' : 'Em criação desde ${r.text('start')}'}',
            icon: Icons.egg_outlined,
            actions: [
              button(
                'Histórico',
                () => attempt(() => history(r)),
                icon: Icons.history,
              ),
              if (r.data['closed'] != true)
                PopupMenuButton<String>(
                  onSelected: (v) => flockAction(r, v),
                  itemBuilder: (_) => [
                    for (final e in flockKinds.entries)
                      PopupMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('Registar acontecimento ▾'),
                  ),
                ),
            ],
          ),
          'resources' => row(
            r.text('name'),
            '${r.text('type') == 'feed' ? 'Ração' : 'Medicamento'} · ${r.text('brand')}\n${r.text('notes')}',
            actions: [
              button('Editar', () => reusable('resource', r), icon: Icons.edit),
            ],
          ),
          'tasks' => row(
            r.text('name'),
            r.kind == 'equipment'
                ? '${r.number('count')} unidades · ${r.text('notes')}'
                : '${r.data['done'] == true ? 'Concluída' : 'Próxima: ${r.text('due')}'} · ${r.text('period')}\n${r.text('notes')}',
            actions: [
              button('Editar', () => reusable(r.kind, r), icon: Icons.edit),
              if (r.kind == 'task' && r.data['done'] != true)
                button(
                  'Marcar como feita',
                  () => attempt(() => service.completeTask(r.id)),
                  icon: Icons.check,
                ),
            ],
          ),
          'sales_history' => row(
            'Venda ${r.id.substring(0, 8)} · ${money(r.number('total'))}',
            '${r.createdAt.toLocal().toString().substring(0, 16)} · ${r.text('user')}\nRecebido: ${money(r.number('paid'))} · Troco: ${money(r.number('change'))}\nDevolvido: ${money(r.number('returned'))}',
            details: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final l in r.data['lines'] as List)
                  Text(
                    '${l['name']} · ${quantityText(amount(l as Json, 'quantity'))} · ${money(amount(l, 'total'))}',
                  ),
              ],
            ),
            actions: [
              button(
                'Comprovativo PDF',
                () => attempt(() => exportSaleReceipt(service, r)),
                icon: Icons.picture_as_pdf,
              ),
              if (service.can(Capability.finance))
                button('Devolução', () => saleReturn(r), icon: Icons.undo),
            ],
          ),
          _ => const SizedBox.shrink(),
        },
      if (widget.section == 'finance') ...[
        const SizedBox(height: 24),
        Text(
          'Xitiques e despesas recorrentes',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        for (final r in extras)
          row(
            r.text('name'),
            r.kind == 'recurring'
                ? '${money(r.number('value'))} · Próximo pagamento: ${r.text('due')}'
                : 'Grupo de xitique · ${r.text('notes')}',
            actions: [
              button('Editar', () => reusable(r.kind, r), icon: Icons.edit),
              if (r.kind == 'recurring')
                button(
                  'Pagar esta prestação',
                  () => form(
                    'Pagar ${r.text('name')}',
                    [methodField],
                    (v) async {
                      await service.payRecurring(r.id, method: v['method']!);
                    },
                    explanation:
                        'Será registada uma despesa de ${money(r.number('value'))} e a próxima data será avançada.',
                  ),
                ),
            ],
          ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: const PrimaryNavigation(selected: '/more'),
    appBar: AppBar(
      title: Text(operationTitles[widget.section] ?? widget.section),
      actions: [
        IconButton(
          onPressed: reload,
          tooltip: 'Actualizar',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: FutureBuilder<void>(
            future: loading,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(child: Text(friendlyError(snapshot.error!)));
              }
              return ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    service.establishments
                            .where(
                              (e) => e.id == service.selectedEstablishmentId,
                            )
                            .firstOrNull
                            ?.name ??
                        '',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 16),
                  Wrap(spacing: 8, runSpacing: 8, children: actions),
                  const SizedBox(height: 16),
                  if (widget.section != 'reports')
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: TextField(
                        decoration: const InputDecoration(
                          labelText: 'Pesquisar',
                          prefixIcon: Icon(Icons.search),
                        ),
                        onChanged: (v) =>
                            setState(() => filter = v.toLowerCase()),
                      ),
                    ),
                  if (widget.section == 'debts')
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Wrap(
                        spacing: 8,
                        children: [
                          for (final e in const {
                            'all': 'Todas',
                            'pending': 'Por pagar',
                            'paid': 'Pagas',
                          }.entries)
                            ChoiceChip(
                              label: Text(e.value),
                              selected: debtFilter == e.key,
                              onSelected: (_) =>
                                  setState(() => debtFilter = e.key),
                            ),
                        ],
                      ),
                    ),
                  ...content(),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}
