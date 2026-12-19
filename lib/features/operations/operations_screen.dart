import '../products/product_thumbnail.dart';
import '../modules/financial_overview.dart';
import '../modules/flock_statistics.dart';
import '../contacts/contacts_screen.dart' as contact_ui;
import '../../core/errors/app_error.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/components.dart';
import '../../app/motion.dart';
import '../../app/illustrations.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../app/providers.dart';
import '../../core/money/money.dart';
import '../foundation/foundation_service.dart';
import 'operation_form.dart';
import '../data/receipt.dart';

const operationTitles = {
  'stock': 'Adicionar stock',
  'movements': 'Movimentos de stock',
  'purchases': 'Histórico de compras',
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
  'in': 'Entrada de aves',
  'count': 'Contagem antes da venda',
  'death': 'Frangos que morreram',
  'feed': 'Dar ração',
  'treatment': 'Dar medicamento',
  'cost': 'Outro custo do lote',
  'sale': 'Vender frangos',
  'other_out': 'Outras saídas',
  'weight': 'Peso médio das aves',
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
  const OperationsScreen({
    super.key,
    required this.section,
    this.type = '',
    this.newFlock = false,
  });
  final bool newFlock;
  final String section, type;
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
  String selectedPeriod = 'all';
  String debtFilter = 'all';
  DateTime? from, to;
  bool consolidated = false;
  @override
  void initState() {
    super.initState();
    loading = load();
    if (widget.section == 'poultry' && widget.newFlock) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          await loading;
        } catch (_) {
          return;
        }
        if (mounted) await createFlock();
      });
    }
  }

  Future<void> load() async {
    contacts = await service.records('contact');
    switch (widget.section) {
      case 'stock':
        stocks = await service.stock();
        metadata = await service.records('product_meta');
      case 'purchases':
        rows = await service.records('purchase');
        stocks = await service.stock();
      case 'movements':
        stocks = await service.stockMovements();
      case 'contacts':
        rows = contacts
            .where(
              (r) =>
                  widget.type.isEmpty ||
                  r.text('type') == widget.type ||
                  r.text('type') == 'both',
            )
            .toList();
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
        extras = await service.resources();
      case 'resources':
        rows = (await service.resources())
            .where((r) => widget.type.isEmpty || r.text('type') == widget.type)
            .toList();
        extras = await service.records('resource_stock');
      case 'tasks':
        rows = [
          ...await service.records('task'),
          ...await service.records('equipment'),
        ];
        rows = rows
            .where((r) => widget.type.isEmpty || r.kind == widget.type)
            .toList();
      case 'reports':
        report = await service.report(
          from: from,
          to: to,
          allStores: consolidated,
          module: 'shop',
        );
      case 'sales_history':
        rows = await service.records('sale');
    }
    if (from != null) {
      rows = rows
          .where(
            (r) => !r.createdAt.isBefore(from!) && r.createdAt.isBefore(to!),
          )
          .toList();
      if (widget.section == 'movements') {
        stocks = stocks.where((r) {
          final date = DateTime.fromMillisecondsSinceEpoch(
            amount(r, 'created_at'),
          );
          return !date.isBefore(from!) && date.isBefore(to!);
        }).toList();
      }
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Theme.of(context).colorScheme.surface,
            content: ActionMotion(
              kind: widget.section == 'poultry' || widget.section == 'resources'
                  ? 'flock'
                  : 'purchase',
              label: 'Registo guardado',
            ),
          ),
        );
      }
    }
  }

  OperationField contactField({
    String initial = '',
    String title = 'Pessoa (obrigatória se ficar dívida)',
    bool advanced = false,
  }) => OperationField(
    'contact',
    title,
    advanced: advanced,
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
  String purchaseProductName(BusinessRecord r) => label(
    stocks.where((p) => p['id'] == r.text('product')).firstOrNull ?? {},
    'name',
  );
  Future<void> editContact([BusinessRecord? r]) async {
    if (await contact_ui.editContact(context, service, r)) reload();
  }

  Future<void> purchase(Json p) => form(
    'Adicionar stock · ${p['name']}',
    [
      const OperationField('qty', 'Quantidade adicionada', initial: '1'),
      OperationField(
        'unit',
        'Unidade',
        initial: p['unit'] as String,
        options: {
          for (final u in service.units.where(
            (u) =>
                u.category ==
                service.unitDefinition(p['unit'] as String).category,
          ))
            u.id: '${u.name} (${u.symbol})',
        },
      ),
      const OperationField(
        'total',
        'Custo total (MT)',
        optional: true,
        hint: 'Em branco: usar o preço de compra registado.',
      ),
      const OperationField(
        'paid',
        'Valor pago agora (MT)',
        optional: true,
        hint: 'Em branco: pagamento total. Para crédito, escreva 0.',
      ),
      const OperationField(
        'packs',
        'Número de embalagens',
        initial: '1',
        advanced: true,
      ),
      const OperationField(
        'discount',
        'Desconto da compra',
        initial: '0',
        advanced: true,
      ),
      const OperationField(
        'transport',
        'Transporte',
        initial: '0',
        advanced: true,
      ),
      contactField(
        title: 'Fornecedor (obrigatório se ficar dívida)',
        advanced: true,
      ),
      dueField,
      methodField,
      const OperationField(
        'expires',
        'Validade (opcional)',
        optional: true,
        advanced: true,
        hint: 'AAAA-MM-DD',
      ),
      const OperationField(
        'batch',
        'Código do lote na embalagem (opcional)',
        optional: true,
        advanced: true,
      ),
    ],
    (v) async {
      final count = int.tryParse(v['packs']!);
      if (count == null || count <= 0) {
        throw const AppError(
          'O número de embalagens deve ser um inteiro positivo.',
        );
      }
      final qty = convertMeasure(
        quantity(v['qty']!) * count,
        service.unitDefinition(v['unit']!),
        service.unitDefinition(p['unit'] as String),
      );
      final total = v['total']!.isEmpty
          ? proportional(amount(p, 'cost_minor'), qty, 1000)
          : cash(v, 'total');
      final acquisition = total - cash(v, 'discount') + cash(v, 'transport');
      await service.purchase(
        productId: p['id'] as String,
        quantity: qty,
        total: total,
        discount: cash(v, 'discount'),
        transport: cash(v, 'transport'),
        paid: v['paid']!.isEmpty ? acquisition : cash(v, 'paid'),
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
          advanced: true,
        ),
        if (kind == 'resource') ...[
          OperationField(
            'type',
            'Tipo',
            initial:
                r?.text('type') ??
                (widget.type == 'treatment' ? 'treatment' : 'feed'),
            options: const {'feed': 'Ração', 'treatment': 'Medicamento'},
          ),
          OperationField(
            'brand',
            'Marca (opcional)',
            initial: r?.text('brand') ?? '',
            optional: true,
            advanced: true,
          ),
          OperationField(
            'manufacturer',
            'Fabricante (opcional)',
            initial: r?.text('manufacturer') ?? '',
            optional: true,
            advanced: true,
          ),
          OperationField(
            'presentation',
            'Embalagem (opcional)',
            initial: r?.text('presentation') ?? '',
            optional: true,
            advanced: true,
            hint: 'Exemplo: saco de 25 kg ou frasco de 100 ml.',
          ),
          OperationField(
            'quantity',
            'Quantidade por embalagem (opcional)',
            initial: r?.text('quantity') ?? '',
            optional: true,
            advanced: true,
          ),
          OperationField(
            'price',
            'Preço de referência',
            initial: Money(r?.number('price') ?? 0).format('').trim(),
          ),
          OperationField(
            'supplier',
            'Fornecedor (opcional)',
            initial: r?.text('supplier') ?? '',
            optional: true,
            advanced: true,
            options: {
              '': 'Sem fornecedor',
              for (final c in contacts) c.id: c.text('name'),
            },
          ),
          OperationField(
            'photo',
            'Fotografia',
            initial: r?.text('photo') ?? '',
            optional: true,
            advanced: true,
          ),
          OperationField(
            'unit',
            'Unidade de registo',
            initial: r?.text('unit').isNotEmpty == true
                ? r!.text('unit')
                : 'kg',
            options: service.unitLabels,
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
            if (kind == 'resource') 'price': cash(v, 'price'),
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
          ? 'Este recurso tem stock próprio na criação. Depois de guardar, use Adicionar stock.'
          : null,
    );
  }

  Future<void> resourcePurchase(BusinessRecord r) => form(
    'Stock avícola · ${r.text('name')}',
    [
      const OperationField('qty', 'Quantidade adicionada', initial: '1'),
      OperationField(
        'unit',
        'Unidade',
        initial: r.text('unit').isEmpty ? 'kg' : r.text('unit'),
        options: {
          for (final u in service.units.where(
            (u) =>
                u.category ==
                service
                    .unitDefinition(
                      r.text('unit').isEmpty ? 'kg' : r.text('unit'),
                    )
                    .category,
          ))
            u.id: u.name,
        },
      ),
      const OperationField('total', 'Custo total (MT)'),
      methodField,
    ],
    (v) async {
      await service.purchaseResource(
        resource: r.id,
        quantity: quantity(v['qty']!),
        unit: v['unit']!,
        total: cash(v, 'total'),
        method: v['method']!,
      );
    },
  );

  Future<void> addPhoto(BusinessRecord r) =>
      form('Fotografia · ${r.text('name')}', [
        const OperationField('photo', 'Fotografia'),
        const OperationField('note', 'Observação', optional: true),
      ], (v) => service.addFlockPhoto(r.id, v['photo']!, note: v['note']!));

  Future<void> createFlock() => form(
    'Novo lote de frangos',
    [
      const OperationField('name', 'Nome do lote'),
      const OperationField('photo', 'Fotografia', optional: true),
      const OperationField('notes', 'Observações (opcional)', optional: true),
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
      contactField(
        title: 'Fornecedor (obrigatório se ficar dívida)',
        advanced: true,
      ),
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
        photo: v['photo']!,
        notes: v['notes']!,
        supplier: v['contact']!,
      );
    },
  );
  Future<void> flockAction(BusinessRecord r, String kind) => form(
    '${flockKinds[kind]} · ${r.text('name')}',
    [
      if (['in', 'death', 'sale', 'other_out', 'count'].contains(kind))
        OperationField(
          'count',
          'Número de aves',
          initial: kind == 'count' ? '${r.number('alive')}' : '',
        ),
      if (kind == 'in' || kind == 'sale' || kind == 'cost')
        const OperationField('value', 'Valor total'),
      if (kind == 'in' || kind == 'cost') methodField,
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
              e.id: '${e.text('name')} · ${e.text('unit')}',
          },
        ),
        const OperationField('qty', 'Quantidade usada'),
      ],
      if (kind == 'weight')
        const OperationField('qty', 'Peso médio por ave (kg)'),
      OperationField('date', 'Data do acontecimento', initial: today()),
      OperationField(
        'note',
        ['in', 'other_out'].contains(kind)
            ? 'Motivo'
            : 'Observações (opcional)',
        optional: !['in', 'other_out'].contains(kind),
      ),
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
    final photos = (await service.records('flock_photo'))
        .where((p) => p.text('flock') == flock.id)
        .toList();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const DialogEmblem(
          Icons.history_rounded,
          color: Color(0xFF168A57),
        ),
        title: Text('Histórico · ${flock.text('name')}'),
        content: SizedBox(
          width: 560,
          child: ListView(
            shrinkWrap: true,
            children: [
              if (flock.text('photo').isNotEmpty)
                ProductThumbnail(
                  photo: flock.text('photo'),
                  name: flock.text('name'),
                  size: 200,
                ),
              for (final p in photos) ...[
                ProductThumbnail(
                  photo: p.text('photo'),
                  name: flock.text('name'),
                  size: 200,
                ),
                Text('${p.text('date')} · ${p.text('note')}'),
              ],
              for (final e in events)
                ListTile(
                  title: Text(flockKinds[e.text('kind')] ?? e.text('kind')),
                  subtitle: Text(
                    '${e.text('date')} · ${e.text('user')} · ${e.number('count')} aves · ${quantityText(e.number('quantity'))}\n${e.text('note')}\nCusto: ${money(e.number('cost'))} · Valor: ${money(e.number('value'))}',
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
        methodField,
      ],
      (v) async {
        await service.returnSale(
          r.id,
          v['product']!,
          quantity(v['qty']!),
          v['reason']!,
          restock: v['restock'] == 'yes',
          refundMethod: v['method'],
        );
      },
      explanation: 'A devolução abate primeiro a dívida ainda por pagar. Escolha o meio pelo qual devolveu o restante.',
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
    'stock' || 'purchases' => [
      button('Registo em massa', () async {
        await context.push('/shop/stock-intake');
        if (mounted && service.signedIn) reload();
      }, icon: Icons.qr_code_scanner),
    ],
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
    Widget? leading,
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
            leading: leading ?? Icon(icon, color: color),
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
    if (widget.section == 'movements') {
      return [
        if (stocks.isEmpty) const Text('Ainda não há movimentos de stock.'),
        for (final r in stocks.where(
          (r) => label(r, 'name').toLowerCase().contains(filter),
        ))
          row(
            label(r, 'name'),
            '${quantityText(amount(r, 'quantity'))} ${label(r, 'unit')} · ${label(r, 'kind')}\n${DateTime.fromMillisecondsSinceEpoch(amount(r, 'created_at')).toLocal()} · ${label(r, 'author')}',
            icon: Icons.swap_vert,
          ),
      ];
    }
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
            '${quantityText(amount(p, 'quantity'))} ${service.unitLabels[p['unit']] ?? p['unit']} · Valor dos produtos: ${money(amount(p, 'value_minor'))}',
            icon: Icons.inventory_2_outlined,
            leading: ProductThumbnail(
              name: label(p, 'name'),
              category: label(p, 'category'),
              photo:
                  metadata
                      .where((r) => r.text('product') == p['id'])
                      .firstOrNull
                      ?.text('photo') ??
                  '',
            ),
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
      return [FinancialReportView(report: report, format: money, end: to)];
    }
    final visible = rows.where(
      (r) =>
          (widget.section != 'debts' ||
              debtFilter == 'all' ||
              (debtFilter == 'paid'
                  ? r.number('paid') >= r.number('total')
                  : r.number('paid') < r.number('total'))) &&
          '${r.text('name')} ${r.text('description')} ${person(r.text('contact'))} ${widget.section == 'purchases' ? person(r.text('supplier')) : ''} ${widget.section == 'purchases' ? purchaseProductName(r) : ''}'
              .toLowerCase()
              .contains(filter),
    );
    final items = <Widget>[
      if (visible.isEmpty)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text('Ainda não existem registos nesta área.'),
        ),
      for (final r in visible)
        switch (widget.section) {
          'purchases' => row(
            stocks
                        .where((p) => p['id'] == r.text('product'))
                        .firstOrNull?['name']
                    as String? ??
                'Produto',
            '${person(r.text('supplier'))} · ${r.createdAt.toLocal().toString().substring(0, 10)}\n${quantityText(r.number('quantity'))} · Total ${money(r.number('total'))} · Pago ${money(r.number('paid'))}\nCusto por unidade: ${money(r.data.containsKey('unitCost') ? r.number('unitCost') : proportional(r.number('total'), 1000, r.number('quantity')))} · Transporte: ${money(r.number('transport'))} · Desconto: ${money(r.number('discount'))}',
          ),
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
          'poultry' => Column(
            children: [
              Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.all(16),
                  onTap: () async {
                    await context.push('/poultry/lot/${r.id}');
                    if (mounted) reload();
                  },
                  leading: r.text('photo').isEmpty
                      ? const IllustratedIcon('chicken', size: 58)
                      : ProductThumbnail(
                          photo: r.text('photo'),
                          category: 'Frango',
                        ),
                  title: Text(
                    r.text('name'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    r.isClosedFlock ? 'Lote fechado' : 'Em criação',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Adicionar fotografia',
                        onPressed: () => addPhoto(r),
                        icon: const Icon(Icons.add_a_photo_outlined),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
              ),
              FlockStatistics(
                flock: r,
                events: const [],
                currency: currency,
                compact: true,
              ),
            ],
          ),
          'resources' => row(
            r.text('name'),
            '${r.text('type') == 'feed' ? 'Ração' : 'Medicamento'} · ${r.text('brand')}\nDisponível: ${quantityText(extras.where((b) => b.text('resource') == r.id).firstOrNull?.number('quantity') ?? 0)} ${service.unitDefinition(r.text('unit').isEmpty ? 'kg' : r.text('unit')).symbol}\n${r.text('notes')}',
            leading: ProductThumbnail(
              photo: r.text('photo'),
              name: r.text('name'),
              category: r.text('type') == 'feed' ? 'Ração' : 'Medicamento',
            ),
            actions: [
              button('Editar', () => reusable('resource', r), icon: Icons.edit),
              button(
                'Adicionar stock',
                () => resourcePurchase(r),
                icon: Icons.add_box_outlined,
              ),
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
              if (service.isAdmin)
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
    if (widget.section == 'finance') {
      return [
        FinanceOverview(records: rows, format: money),
        ExpansionTile(
          title: Text('Registos e despesas (${visible.length})'),
          leading: const MotionIllustration(
            child: Icon(Icons.receipt_long, color: KadurnoTheme.orange),
          ),
          children: items,
        ),
      ];
    }
    return items;
  }

  Widget periodFilters() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final e in const {
          'all': 'Tudo',
          'today': 'Hoje',
          'week': 'Semana',
          'month': 'Mês',
          'custom': 'Personalizado',
        }.entries)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(e.value),
              selected: selectedPeriod == e.key,
              onSelected: (_) async {
                final now = DateTime.now(),
                    today = DateTime(
                      DateTime.now().year,
                      DateTime.now().month,
                      DateTime.now().day,
                    );
                if (e.key == 'custom') {
                  final range = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(2000),
                    lastDate: now.add(const Duration(days: 1)),
                  );
                  if (range == null || !mounted) return;
                  from = range.start;
                  to = range.end.add(const Duration(days: 1));
                } else {
                  from = switch (e.key) {
                    'today' => today,
                    'week' => today.subtract(const Duration(days: 6)),
                    'month' => DateTime(now.year, now.month),
                    _ => null,
                  };
                  to = from == null ? null : today.add(const Duration(days: 1));
                }
                selectedPeriod = e.key;
                reload();
              },
            ),
          ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: const AppMenu(),
    bottomNavigationBar: PrimaryNavigation(
      selected:
          '/operations/${widget.section}${widget.type.isEmpty ? '' : '?type=${widget.type}'}',
    ),
    appBar: AppBar(
      leadingWidth: 56,
      leading: const AppNavigationLeading(),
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
                return const ContentSkeleton();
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
                  if ([
                    'reports',
                    'sales_history',
                    'purchases',
                    'finance',
                    'movements',
                  ].contains(widget.section)) ...[
                    periodFilters(),
                    const SizedBox(height: 16),
                  ],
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
