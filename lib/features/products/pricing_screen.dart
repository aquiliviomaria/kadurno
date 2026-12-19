import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/components.dart';
import '../../app/financial_charts.dart';
import '../../app/motion.dart';
import '../../app/navigation.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/errors/app_error.dart';
import '../../core/money/money.dart';
import '../../core/money/pricing.dart';
import '../foundation/foundation_service.dart';
import '../operations/operation_form.dart';

class PricingScreen extends ConsumerStatefulWidget {
  const PricingScreen({super.key, this.initialMode});
  final String? initialMode;
  @override
  ConsumerState<PricingScreen> createState() => _PricingScreenState();
}

class _PricingScreenState extends ConsumerState<PricingScreen> {
  FoundationService get s => ref.read(foundationProvider);
  final name = TextEditingController();
  final fields = <String, TextEditingController>{
    for (final key in [
      'profit',
      'hour',
      'materials',
      'transport',
      'other',
      'fixed',
      'packaging',
      'energy',
      'labor',
      'tax',
      'payment',
      'commission',
      'platform',
      'fees',
    ])
      key: TextEditingController(text: '0'),
    'duration': TextEditingController(text: '1'),
    'yield': TextEditingController(text: '1'),
    'margin': TextEditingController(text: '30'),
    'manual': TextEditingController(),
  };
  String? mode;
  String profitMode = 'margin';
  String rounding = 'cent', productionUnit = 'Unidade';
  bool history = false;
  String? editingId;
  int? editingRevision;
  final drafts = <String, Json>{};
  List<Json> ingredients = [];
  List<BusinessRecord> saved = [];
  List<CatalogItem> products = [];
  late Future<void> loading;
  String? error;
  PricingResult? result;
  bool saving = false;
  int recipeCost = 0;
  @override
  void initState() {
    super.initState();
    mode = widget.initialMode ?? 'service';
    rounding = s.business!.rounding;
    loading = load();
    for (final controller in fields.values) {
      controller.addListener(invalidateResult);
    }
  }

  void invalidateResult() {
    if (mounted && result != null) setState(() => result = null);
  }

  Future<void> load() async {
    saved = await s.records('pricing_calculation');
    if (!mounted) return;
    if (s.business!.commercial) products = await s.listProducts();
  }

  @override
  void dispose() {
    name.dispose();
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  int cash(String key) =>
      Money.parse(fields[key]!.text.trim().isEmpty ? '0' : fields[key]!.text)
          .minor;
  String money(int n) => '${n < 0 ? '−' : ''}${Money(n.abs()).format('MZN')}';
  Widget field(String key, String label, {String? hint}) => EntryField(
    fields[key]!,
    label,
    optional: true,
    hint: hint,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
  );
  Future<void> ingredient([Json? existing, bool fromCatalog = false]) async {
    var initial = existing ?? <String, dynamic>{};
    final choices = <Json>[
      for (final p in products)
        {
          'name': p.product.name,
          'unit': p.product.unit,
          'purchaseQty': 1000,
          'purchaseCost': p.product.costMinor,
          'qty': 1000,
        },
      for (final r in saved.where((r) => r.text('mode') == 'food'))
        for (final i in (r.data['ingredients'] as List? ?? []))
          Map<String, dynamic>.from(i as Map),
    ];
    if (fromCatalog && existing == null && choices.isNotEmpty) {
      final selected = await showModalBottomSheet<Json>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(ctx).height * .65,
            child: ListView(
              children: [
                ListTile(
                  title: const Text('Novo ingrediente'),
                  leading: const Icon(Icons.add),
                  onTap: () => Navigator.pop(ctx, <String, dynamic>{}),
                ),
                for (final i in choices)
                  ListTile(
                    title: Text(label(i, 'name')),
                    subtitle: Text(
                      '${money(amount(i, 'purchaseCost'))} / ${quantityText(amount(i, 'purchaseQty'))} ${label(i, 'unit')}',
                    ),
                    onTap: () => Navigator.pop(ctx, i),
                  ),
              ],
            ),
          ),
        ),
      );
      if (selected == null || !mounted) return;
      initial = selected;
    }
    final unit = label(initial, 'unit').isEmpty ? 'kg' : label(initial, 'unit');
    if (!mounted) return;
    final success = await operationForm(
      context,
      'Ingrediente',
      [
        OperationField(
          'name',
          'Nome',
          initial: label(initial, 'name'),
          group: 'O que vai usar',
        ),
        OperationField(
          'qty',
          'Quantidade utilizada',
          initial: quantityText(
            amount(initial, 'qty') == 0 ? 1000 : amount(initial, 'qty'),
          ),
        ),
        OperationField(
          'unit',
          'Unidade utilizada',
          initial: unit,
          options: s.unitLabels,
        ),
        OperationField(
          'purchaseQty',
          'Quantidade comprada',
          group: 'O que comprou',
          initial: quantityText(
            amount(initial, 'purchaseQty') == 0
                ? 1000
                : amount(initial, 'purchaseQty'),
          ),
        ),
        OperationField(
          'purchaseUnit',
          'Unidade da compra',
          initial: label(initial, 'purchaseUnit').isEmpty
              ? unit
              : label(initial, 'purchaseUnit'),
          options: s.unitLabels,
        ),
        OperationField(
          'cost',
          'Custo de aquisição (MT)',
          initial: Money(amount(initial, 'purchaseCost')).format('').trim(),
        ),
      ],
      (v) async {
        final qty = quantity(v['qty']!), bought = quantity(v['purchaseQty']!);
        if (qty <= 0 || bought <= 0) {
          throw const AppError('As quantidades devem ser maiores que zero.');
        }
        final used = convertMeasure(
          qty,
          s.unitDefinition(v['unit']!),
          s.unitDefinition(v['purchaseUnit']!),
        );
        final cost = Money.parse(v['cost']!).minor;
        final data = <String, dynamic>{
          'name': v['name'],
          'qty': qty,
          'unit': v['unit'],
          'purchaseQty': bought,
          'purchaseUnit': v['purchaseUnit'],
          'purchaseCost': cost,
          'cost': proportional(cost, used, bought),
        };
        if (existing != null) {
          ingredients[ingredients.indexOf(existing)] = data;
        } else {
          ingredients.add(data);
        }
      },
      popup: true,
    );
    if (success && mounted) setState(() => result = null);
  }

  Json inputs() => {
    'name': name.text.trim(),
    'mode': mode,
    'profitMode': profitMode,
    'fields': {for (final e in fields.entries) e.key: e.value.text},
    'ingredients': ingredients,
    'productionUnit': productionUnit,
    'rounding': rounding,
  };

  void calculate() {
    try {
      final quote = pricingFromInputs(inputs());
      setState(() {
        recipeCost = ingredients.fold<int>(0, (n, i) => n + amount(i, 'cost'));
        result = quote;
        error = null;
      });
    } catch (e) {
      setState(() {
        error = friendlyError(e);
        result = null;
      });
    }
  }

  Future<void> save() async {
    if (saving) return;
    calculate();
    if (result == null) return;
    setState(() => saving = true);
    try {
      editingId = await s.savePricingCalculation(
        inputs(),
        id: editingId,
        revision: editingRevision,
      );
      if (!mounted) return;
      await load();
      editingRevision = saved.firstWhere((r) => r.id == editingId).revision;
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Cálculo guardado.')));
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Json draft() => {
    'editingId': editingId,
    'editingRevision': editingRevision,
    'name': name.text,
    'profitMode': profitMode,
    'rounding': rounding,
    'productionUnit': productionUnit,
    'fields': {for (final e in fields.entries) e.key: e.value.text},
    'ingredients': [for (final i in ingredients) Map<String, dynamic>.from(i)],
  };

  void selectMode(String next, {bool fresh = false}) {
    setState(() {
      if (!fresh) drafts[mode!] = draft();
      mode = next;
      final d = fresh ? null : drafts[next];
      editingId = d?['editingId'] as String?;
      editingRevision = d?['editingRevision'] as int?;
      name.text = d?['name'] as String? ?? '';
      profitMode = d?['profitMode'] as String? ?? 'margin';
      rounding = d?['rounding'] as String? ?? s.business!.rounding;
      productionUnit = d?['productionUnit'] as String? ?? 'Unidade';
      for (final e in fields.entries) {
        e.value.text =
            (d?['fields'] as Map?)?[e.key] as String? ??
            switch (e.key) {
              'duration' || 'yield' => '1',
              'margin' => '30',
              'manual' => '',
              _ => '0',
            };
      }
      ingredients = [
        for (final i in d?['ingredients'] as List? ?? [])
          Map<String, dynamic>.from(i as Map),
      ];
      result = null;
      error = null;
      if (fresh) history = false;
    });
  }

  void restore(BusinessRecord r) {
    setState(() {
      history = false;
      editingId = r.id;
      editingRevision = r.revision;
      mode = r.text('mode');
      profitMode = r.text('profitMode') == 'amount' ? 'amount' : 'margin';
      name.text = r.text('name');
      rounding = r.text('rounding');
      productionUnit = r.text('productionUnit');
      final values = r.data['fields'] as Map;
      for (final e in fields.entries) {
        e.value.text = '${values[e.key] ?? '0'}';
      }
      ingredients = [
        for (final i in r.data['ingredients'] as List)
          Map<String, dynamic>.from(i as Map),
      ];
      result = null;
      error = null;
    });
  }

  Widget estimateChart(PricingResult? quote) => MoneyChart(
    title: 'Resultado estimado',
    caption: quote == null
        ? 'Calcule para ver a estimativa.'
        : 'Por ${mode == 'food' ? 'unidade produzida' : 'serviço'}',
    format: money,
    values: [
      ChartValue(
        'Custos',
        quote?.cost ?? 0,
        KadurnoTheme.orange,
        Icons.shopping_bag_outlined,
      ),
      ChartValue(
        'Taxas',
        quote?.fees ?? 0,
        KadurnoTheme.blue,
        Icons.receipt_long,
      ),
      ChartValue(
        'Lucro',
        quote?.profit ?? 0,
        (quote?.profit ?? 0) < 0 ? KadurnoTheme.debt : KadurnoTheme.success,
        Icons.savings_outlined,
      ),
    ],
  );

  Future<void> details(BusinessRecord record) async {
    try {
      final quote = pricingFromInputs(record.data);
      final edit = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(record.text('name')),
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 24,
          ),
          contentPadding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    record.text('mode') == 'food'
                        ? 'Alimentos e bebidas'
                        : 'Serviço',
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Preço final: ${money(quote.price)}',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  estimateChart(quote),
                  if (record.text('mode') == 'food') ...[
                    const SizedBox(height: 16),
                    Text(
                      'Produção: ${(record.data['fields'] as Map)['yield']} ${record.text('productionUnit')}',
                    ),
                    for (final raw in record.data['ingredients'] as List)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.restaurant_outlined,
                          color: KadurnoTheme.orange,
                        ),
                        title: Text('${raw['name']}'),
                        subtitle: Text(
                          '${quantityText(raw['qty'] as int)} ${raw['unit']}',
                        ),
                        trailing: Text(money(raw['cost'] as int)),
                      ),
                  ],
                  Text('Margem efectiva: ${quote.margin.toStringAsFixed(2)}%'),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Custos e opções'),
                    children: [
                      for (final entry in const {
                        'duration': 'Duração (horas)',
                        'hour': 'Custo por hora (MT)',
                        'materials': 'Materiais (MT)',
                        'packaging': 'Embalagem por unidade (MT)',
                        'energy': 'Energia por unidade (MT)',
                        'labor': 'Trabalho por unidade (MT)',
                        'transport': 'Transporte (MT)',
                        'fixed': 'Custos fixos (MT)',
                        'other': 'Outros custos (MT)',
                        'margin': 'Margem pretendida (%)',
                        'profit': 'Lucro pretendido (MT)',
                        'tax': 'Impostos (%)',
                        'payment': 'Taxa de pagamento (%)',
                        'commission': 'Comissão (%)',
                        'platform': 'Plataforma / delivery (%)',
                        'fees': 'Outras taxas (%)',
                        'manual': 'Preço manual (MT)',
                      }.entries)
                        if ((record.text('mode') == 'service' ||
                                ![
                                  'duration',
                                  'hour',
                                  'materials',
                                ].contains(entry.key)) &&
                            (record.text('profitMode') == 'amount'
                                ? entry.key != 'margin'
                                : entry.key != 'profit') &&
                            !['', '0'].contains(
                              '${(record.data['fields'] as Map)[entry.key] ?? ''}',
                            ))
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(entry.value),
                            subtitle: Text(
                              '${(record.data['fields'] as Map)[entry.key]}',
                            ),
                          ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Fechar'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Editar'),
            ),
          ],
        ),
      );
      if (edit == true && mounted) restore(record);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  Future<void> deleteCalculation(BusinessRecord record) async {
    final deleted = await operationForm(
      context,
      'Apagar cálculo',
      [const OperationField('reason', 'Motivo')],
      (values) => s.deleteRecord(record.id, record.revision, values['reason']!),
      popup: true,
      saveLabel: 'Apagar',
      explanation:
          'Apagar “${record.text('name')}”? A alteração fica no histórico.',
    );
    if (!deleted || !mounted) return;
    await load();
    if (!mounted) return;
    drafts.removeWhere((_, d) => d['editingId'] == record.id);
    if (editingId == record.id) {
      selectMode(mode!, fresh: true);
    }
    setState(() => history = true);
  }

  Widget fees() => Column(
    children: [
      field('tax', 'Impostos (%)'),
      field('payment', 'Taxa de pagamento electrónico (%)'),
      field('commission', 'Comissão de venda (%)'),
      field('platform', 'Plataforma / delivery (%)'),
      field('fees', 'Outras taxas (%)'),
    ],
  );
  Widget costs() => Column(
    children: [
      if (mode == 'service') ...[
        field(
          'materials',
          'Materiais (MT)',
          hint: 'Quanto gastei nos materiais?',
        ),
        field('transport', 'Transporte ou deslocação (MT)'),
        field('other', 'Outros gastos (MT)'),
        ExpansionTile(
          title: const Text('Cobrar pelo tempo (opcional)'),
          maintainState: true,
          children: [
            field('hour', 'Valor da hora (MT)'),
            field('duration', 'Duração (horas)'),
          ],
        ),
      ] else
        field('packaging', 'Embalagem por unidade (MT)'),
      ExpansionTile(
        title: const Text('Mais opções'),
        subtitle: const Text('Custos adicionais e impostos opcionais'),
        maintainState: true,
        children: [
          fees(),
          if (mode == 'food') ...[
            field('energy', 'Energia / gás por unidade (MT)'),
            field('labor', 'Mão de obra por unidade (MT)'),
          ],
          if (mode == 'food')
            field(
              'transport',
              mode == 'food'
                  ? 'Transporte por unidade (MT)'
                  : 'Transporte (MT)',
            ),
          field(
            'fixed',
            mode == 'food'
                ? 'Custos fixos por unidade (MT)'
                : 'Rateio de custos fixos (MT)',
          ),
          if (mode == 'food')
            field(
              'other',
              mode == 'food'
                  ? 'Outros custos por unidade (MT)'
                  : 'Outros custos directos (MT)',
            ),
        ],
      ),
    ],
  );
  Widget resultPanel() {
    final r = result!;
    String percent(double n) => n.toStringAsFixed(2).replaceAll('.', ',');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFFE0EEDC),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            children: [
              const Text(
                'Preço de venda recomendado',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: KadurnoTheme.green,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                money(r.recommended),
                style: const TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF075C3F),
                ),
              ),
              if (mode == 'food')
                const Text(
                  'Por unidade produzida',
                  style: TextStyle(fontSize: 12),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                children: [
                  Text('Custo ${mode == 'food' ? 'por unidade' : 'total'}'),
                  Text(
                    money(r.cost),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 44, child: VerticalDivider()),
            Expanded(
              child: Column(
                children: [
                  const Text('Lucro estimado'),
                  Text(
                    money(r.profit),
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: r.profit < 0 ? KadurnoTheme.debt : null,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        estimateChart(r),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFFFE7CC),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.lightbulb_rounded,
                color: KadurnoTheme.orange,
                size: 30,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Com este preço final, a margem é de ${percent(r.margin)}%.',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ],
          ),
        ),
        if (r.profit < 0)
          const ErrorNotice('Este preço não cobre os custos e as taxas.'),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: saving ? null : save,
          icon: const Icon(Icons.check_rounded),
          label: Text(
            saving
                ? 'A guardar…'
                : editingId == null
                ? 'Guardar cálculo'
                : 'Guardar alterações',
          ),
        ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Detalhes do cálculo'),
          children: [
            Text('Preço final: ${money(r.price)}'),
            if (mode == 'food') ...[
              Text('Custo dos ingredientes da receita: ${money(recipeCost)}'),
              Text('Produção: ${fields['yield']!.text} $productionUnit'),
              Text(
                'Custo total da produção: ${money(recipeCost + proportional(cash('packaging') + cash('energy') + cash('transport') + cash('labor') + cash('fixed') + cash('other'), quantity(fields['yield']!.text), 1000))}',
              ),
              Text(
                'Lucro se vender tudo: ${money(proportional(r.profit.abs(), quantity(fields['yield']!.text), 1000) * (r.profit < 0 ? -1 : 1))}',
              ),
            ],
            Text(
              'Custo ${mode == 'food' ? 'por unidade' : 'total'}: ${money(r.cost)}',
            ),
            Text('Taxas sobre a venda: ${money(r.fees)}'),
            Text('Lucro estimado: ${money(r.profit)}'),
            Text('Margem efectiva: ${percent(r.margin)}%'),
            Text('Acréscimo sobre o custo: ${percent((r.markup - 1) * 100)}%'),
            const Text(
              'Estimativa baseada nos valores introduzidos. Margem é a parte do preço que sobra como lucro; acréscimo é o valor adicionado ao custo.',
            ),
          ],
        ),
      ],
    );
  }

  Widget profitFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Quanto quer ganhar?',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Formato do lucro',
              icon: const Icon(Icons.more_horiz),
              onSelected: (v) => setState(() {
                profitMode = v;
                result = null;
              }),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'margin',
                  child: Text('Margem em percentagem'),
                ),
                PopupMenuItem(
                  value: 'amount',
                  child: Text('Valor de lucro em MT'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (profitMode == 'amount')
          field(
            'profit',
            'Lucro pretendido (MT)',
            hint: mode == 'food'
                ? 'Lucro da produção inteira.'
                : 'O valor que quero ganhar depois dos gastos e taxas.',
          ),
        if (profitMode == 'margin') ...[
          Row(
            children: [
              const Expanded(child: Text('Margem de lucro')),
              SizedBox(
                width: 100,
                child: TextField(
                  controller: fields['margin'],
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Margem (%)',
                    labelStyle: TextStyle(fontSize: 11),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 12,
                    ),
                    suffixText: '%',
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: fields['margin']!,
            builder: (context, value, _) => Slider(
              min: 0,
              max: 90,
              divisions: 90,
              value: (double.tryParse(value.text.replaceAll(',', '.')) ?? 0)
                  .clamp(0.0, 90.0),
              label: '${value.text}%',
              onChanged: (v) {
                fields['margin']!.text = v.round().toString();
              },
            ),
          ),
        ],
        const SizedBox(height: 8),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Arredondamento e preço manual'),
          children: [
            choiceField(
              label: 'Arredondamento',
              value: rounding,
              options: roundings,
              onChanged: (v) {
                setState(() {
                  rounding = v;
                  result = null;
                });
              },
            ),
            TextField(
              controller: fields['manual'],
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Preço final manual (opcional)',
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ],
    );
  }

  Widget yieldFields() {
    return Column(
      children: [
        field('yield', 'Quantas unidades ou porções produz?'),
        DropdownButtonFormField<String>(
          key: ValueKey('production-$productionUnit'),
          initialValue:
              [
                'Unidade',
                'Porção',
                'Fatia',
                'Copo',
                'Garrafa',
              ].contains(productionUnit)
              ? productionUnit
              : 'Outra',
          decoration: const InputDecoration(labelText: 'Unidade de produção'),
          items: [
            for (final u in [
              'Unidade',
              'Porção',
              'Fatia',
              'Copo',
              'Garrafa',
              'Outra',
            ])
              DropdownMenuItem(value: u, child: Text(u)),
          ],
          onChanged: (v) => setState(() => productionUnit = v!),
        ),
        if (![
          'Unidade',
          'Porção',
          'Fatia',
          'Copo',
          'Garrafa',
        ].contains(productionUnit))
          TextFormField(
            initialValue: productionUnit == 'Outra' ? '' : productionUnit,
            decoration: const InputDecoration(
              labelText: 'Nome da unidade personalizada',
            ),
            onChanged: (v) => productionUnit = v,
          ),
      ],
    );
  }

  Widget ingredientFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final i in ingredients)
          Card(
            child: ListTile(
              title: Text(label(i, 'name')),
              subtitle: Text(
                '${quantityText(amount(i, 'qty'))} ${label(i, 'unit')} · ${money(amount(i, 'cost'))}',
              ),
              onTap: () => ingredient(i),
              trailing: IconButton(
                tooltip: 'Retirar ingrediente',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => setState(() {
                  ingredients.remove(i);
                  result = null;
                }),
              ),
            ),
          ),
        OutlinedButton.icon(
          onPressed: () => ingredient(),
          icon: const Icon(Icons.add),
          label: const Text('Adicionar ingrediente'),
        ),
        TextButton.icon(
          onPressed: () => ingredient(null, true),
          icon: const Icon(Icons.inventory_2_outlined),
          label: const Text('Escolher da loja ou do histórico'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: const AppMenu(),
    appBar: AppBar(
      title: const Text('Precificar'),
      leadingWidth: 56,
      leading: const AppNavigationLeading(),
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: FutureBuilder<void>(
          future: loading,
          builder: (context, snap) {
            if (snap.hasError) return ErrorNotice(friendlyError(snap.error!));
            if (snap.connectionState != ConnectionState.done) {
              return const ContentSkeleton();
            }
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Row(
                  children: [
                    for (final item in const [
                      ('service', 'Serviços'),
                      ('food', 'Alimentos e bebidas'),
                    ])
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: mode == item.$1
                                  ? KadurnoTheme.green
                                  : const Color(0xFFF0ECF3),
                              foregroundColor: mode == item.$1
                                  ? Colors.white
                                  : const Color(0xFF25272B),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 12,
                              ),
                            ),
                            onPressed: () => selectMode(item.$1),
                            child: Text(item.$2),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: false,
                      icon: Icon(Icons.add_circle_outline),
                      label: Text('Novo'),
                    ),
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.history_rounded),
                      label: Text('Histórico'),
                    ),
                  ],
                  selected: {history},
                  onSelectionChanged: (v) => setState(() => history = v.single),
                ),
                const SizedBox(height: 16),
                if (history) ...[
                  if (!saved.any((r) => r.text('mode') == mode))
                    const SectionCard(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'Ainda sem cálculos guardados. Crie o primeiro em Novo.',
                        ),
                      ),
                    ),
                  for (final r in saved.where((r) => r.text('mode') == mode))
                    Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        leading: MotionIllustration(
                          child: Icon(
                            mode == 'food'
                                ? Icons.restaurant_rounded
                                : Icons.handyman_rounded,
                            color: KadurnoTheme.orange,
                          ),
                        ),
                        title: Text(r.text('name')),
                        subtitle: Text(
                          '${r.createdAt.toLocal().day}/${r.createdAt.toLocal().month}/${r.createdAt.toLocal().year}',
                        ),
                        onTap: () => details(r),
                        trailing: PopupMenuButton<String>(
                          tooltip: 'Opções de ${r.text('name')}',
                          onSelected: (action) {
                            if (action == 'view') details(r);
                            if (action == 'edit') restore(r);
                            if (action == 'delete') deleteCalculation(r);
                          },
                          itemBuilder: (_) => [
                            const PopupMenuItem(
                              value: 'view',
                              child: Text('Ver detalhes'),
                            ),
                            const PopupMenuItem(
                              value: 'edit',
                              child: Text('Editar'),
                            ),
                            if (s.isAdmin)
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text('Apagar'),
                              ),
                          ],
                        ),
                      ),
                    ),
                ] else ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          mode == 'service'
                              ? 'Serviço e custos'
                              : 'Receita e ingredientes',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      TextButton(
                        onPressed: () => selectMode(mode!, fresh: true),
                        child: const Text('Limpar'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SectionCard(
                    key: ValueKey(mode),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        EntryField(name, 'Nome do serviço ou receita'),
                        if (mode == 'food') ...[
                          ingredientFields(),
                          const SizedBox(height: 16),
                          yieldFields(),
                          const SizedBox(height: 16),
                        ],
                        costs(),
                        const Divider(height: 32),
                        profitFields(),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: calculate,
                          icon: const Icon(Icons.calculate_outlined),
                          label: const Text('Calcular'),
                        ),
                        ErrorNotice(error),
                        if (result != null) ...[
                          const SizedBox(height: 20),
                          resultPanel(),
                        ] else ...[
                          const SizedBox(height: 20),
                          estimateChart(null),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    ),
  );
}
