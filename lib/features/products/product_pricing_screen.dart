import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/components.dart';
import '../../app/navigation.dart';
import '../../app/providers.dart';
import '../../core/money/money.dart';
import '../foundation/foundation_service.dart';
import 'unit_picker.dart';

class ProductPricingScreen extends ConsumerStatefulWidget {
  const ProductPricingScreen({super.key});
  @override
  ConsumerState<ProductPricingScreen> createState() =>
      _ProductPricingScreenState();
}

class _ExtraCost {
  _ExtraCost(String label)
    : name = TextEditingController(text: label),
      value = TextEditingController(text: '0');
  final TextEditingController name, value;
  void dispose() {
    name.dispose();
    value.dispose();
  }
}

class _ProductPricingScreenState extends ConsumerState<ProductPricingScreen> {
  final cost = TextEditingController(),
      percent = TextEditingController(text: '5'),
      manual = TextEditingController(),
      name = TextEditingController(),
      qty = TextEditingController(text: '1');
  final extras = [
    _ExtraCost('Transporte'),
    _ExtraCost('Embalagem'),
    _ExtraCost('Outros custos'),
  ];
  String mode = 'margin', unit = 'unit', saleUnit = 'unit', rounding = 'cent';
  PriceQuote? quote;
  int? finalPrice;
  String? error;
  FoundationService get s => ref.read(foundationProvider);
  @override
  void initState() {
    super.initState();
    rounding = s.business!.rounding;
  }

  @override
  void dispose() {
    for (final c in [cost, percent, manual, name, qty]) {
      c.dispose();
    }
    for (final e in extras) {
      e.dispose();
    }
    super.dispose();
  }

  void calculate() {
    setState(() {
      error = null;
      quote = null;
      finalPrice = null;
      try {
        final total =
            Money.parse(cost.text).minor +
            extras.fold<int>(0, (n, e) => n + Money.parse(e.value.text).minor);
        final count = convertMeasure(
          quantity(qty.text),
          s.unitDefinition(unit),
          s.unitDefinition(saleUnit),
        );
        quote = priceQuote(
          totalMinor: total,
          quantityMilli: count,
          basisPoints: Money.parse(percent.text).minor,
          markup: mode == 'markup',
          rounding: PriceRounding.values.byName(rounding),
        );
        finalPrice = manual.text.trim().isEmpty
            ? quote!.recommended.minor
            : Money.parse(manual.text).minor;
      } catch (e) {
        error = friendlyError(e);
      }
    });
  }

  String money(int n) =>
      '${n < 0 ? '−' : ''}${Money(n.abs()).format(s.business!.currency)}';
  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: const AppMenu(),
    appBar: AppBar(
      leadingWidth: 56,
      leading: const AppNavigationLeading(),
      title: const Text('Precificar'),
    ),
    bottomNavigationBar: const PrimaryNavigation(selected: '/pricing'),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                'Um preço bem pensado',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Pode calcular qualquer produto. Não precisa de o registar na loja.',
              ),
              const SizedBox(height: 20),
              EntryField(
                cost,
                'Preço de compra (${s.business!.currency})',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
              EntryField(
                percent,
                'Lucro pretendido (%)',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
              choiceField(
                label: 'Tipo de cálculo',
                value: mode,
                options: const {
                  'margin': 'Margem sobre o preço de venda',
                  'markup': 'Acréscimo sobre o custo',
                },
                onChanged: (v) => setState(() => mode = v),
              ),
              Text(
                mode == 'margin'
                    ? 'Margem de 5%: em cada 100 MT de venda, 5 MT são lucro bruto.'
                    : 'Acréscimo de 5%: acrescenta 5 MT a cada 100 MT de custo.',
              ),
              ExpansionTile(
                title: const Text('Produto e quantidades'),
                children: [
                  EntryField(
                    name,
                    'Nome do produto (opcional)',
                    optional: true,
                  ),
                  EntryField(
                    qty,
                    'Quantidade comprada',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                  UnitPicker(
                    service: s,
                    value: unit,
                    label: 'Unidade da compra',
                    onChanged: (v) => setState(() {
                      unit = v;
                      saleUnit = v;
                    }),
                  ),
                  choiceField(
                    label: 'Vender por',
                    value: saleUnit,
                    options: {
                      for (final u in s.units.where(
                        (u) => u.category == s.unitDefinition(unit).category,
                      ))
                        u.id: u.name,
                    },
                    onChanged: (v) => setState(() => saleUnit = v),
                  ),
                ],
              ),
              ExpansionTile(
                title: const Text('Custos adicionais'),
                children: [
                  for (final e in extras)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: e.name,
                              decoration: const InputDecoration(
                                labelText: 'Descrição',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: e.value,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: const InputDecoration(
                                labelText: 'Valor (MT)',
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Retirar custo',
                            onPressed: () => setState(() {
                              extras.remove(e);
                              e.dispose();
                            }),
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                        ],
                      ),
                    ),
                  TextButton.icon(
                    onPressed: () => setState(() => extras.add(_ExtraCost(''))),
                    icon: const Icon(Icons.add),
                    label: const Text('Adicionar custo'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              choiceField(
                label: 'Arredondamento',
                value: rounding,
                options: roundings,
                onChanged: (v) => setState(() => rounding = v),
              ),
              EntryField(
                manual,
                'Preço final manual (opcional)',
                optional: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
              ErrorNotice(error),
              FilledButton(
                onPressed: calculate,
                child: const Text('Calcular preço'),
              ),
              if (quote != null && finalPrice != null) ...[
                const SizedBox(height: 20),
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (name.text.isNotEmpty) Text(name.text),
                      Text(
                        'Preço final por ${s.unitDefinition(saleUnit).name}',
                      ),
                      Text(
                        money(finalPrice!),
                        style: Theme.of(context).textTheme.headlineLarge,
                      ),
                      const SizedBox(height: 16),
                      Text('Custo total: ${money(quote!.total.minor)}'),
                      Text(
                        'Custo por unidade: ${money(quote!.unitCost.minor)}',
                      ),
                      Text(
                        'Preço mínimo sem perda: ${money(quote!.minimum.minor)}',
                      ),
                      Text(
                        'Preço recomendado: ${money(quote!.recommended.minor)}',
                      ),
                      Text(
                        'Lucro bruto por unidade: ${money(finalPrice! - quote!.unitCost.minor)}',
                      ),
                      if (finalPrice! < quote!.minimum.minor)
                        const ErrorNotice(
                          'O preço final não cobre todos os custos.',
                        ),
                      const SizedBox(height: 8),
                      const Text(
                        'Inclui os custos introduzidos. Outros gastos do negócio e impostos não incluídos podem reduzir o lucro.',
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
