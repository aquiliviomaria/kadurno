import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/components.dart';
import '../../app/providers.dart';
import '../../core/money/money.dart';

class PricingScreen extends ConsumerStatefulWidget {
  const PricingScreen({super.key});
  @override
  ConsumerState<PricingScreen> createState() => _PricingScreenState();
}

class _PricingScreenState extends ConsumerState<PricingScreen> {
  final cost = TextEditingController(),
      percent = TextEditingController(),
      manual = TextEditingController();
  String mode = 'margin';
  late String rounding;
  Money? result, base;
  String? error;
  @override
  void initState() {
    super.initState();
    rounding = ref.read(foundationProvider).business!.rounding;
  }

  @override
  void dispose() {
    cost.dispose();
    percent.dispose();
    manual.dispose();
    super.dispose();
  }

  void calculate() {
    setState(() {
      result = null;
      base = null;
      error = null;
      try {
        base = Money.parse(cost.text);
        final rule = PriceRounding.values.byName(rounding);
        result = switch (mode) {
          'manual' => Money.parse(manual.text),
          'markup' => base!.withMarkup(
            Money.parse(percent.text).minor,
            rounding: rule,
          ),
          _ => base!.withMargin(
            Money.parse(percent.text).minor,
            rounding: rule,
          ),
        };
      } catch (e) {
        error = friendlyError(e);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final currency = ref.read(foundationProvider).business!.currency;
    final difference = result != null && base != null
        ? result!.minor - base!.minor
        : null;
    return Scaffold(
      appBar: AppBar(title: const Text('Calcular preço')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  'Um preço bem pensado',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Veja por quanto pode vender. Este cálculo não muda o preço guardado nos produtos.',
                ),
                const SizedBox(height: 24),
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      choiceField(
                        label: 'Como quer escolher o preço?',
                        value: mode,
                        options: const {
                          'margin': 'Lucro como parte do preço',
                          'markup': 'Acrescentar ao custo',
                          'manual': 'Preço manual',
                        },
                        onChanged: (v) => setState(() {
                          mode = v;
                          result = null;
                        }),
                      ),
                      EntryField(cost, 'Quanto custou ($currency)'),
                      if (mode == 'manual')
                        EntryField(manual, 'Preço final ($currency)')
                      else
                        EntryField(
                          percent,
                          mode == 'margin'
                              ? 'Lucro como parte do preço (%)'
                              : 'Quanto acrescentar (%)',
                        ),
                      if (mode != 'manual')
                        choiceField(
                          label: 'Arredondamento',
                          value: rounding,
                          options: roundings,
                          onChanged: (v) => setState(() {
                            rounding = v;
                            result = null;
                          }),
                        ),
                      ErrorNotice(error),
                      FilledButton(
                        onPressed: calculate,
                        child: const Text('Calcular preço'),
                      ),
                    ],
                  ),
                ),
                if (result != null) ...[
                  const SizedBox(height: 24),
                  SectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('PREÇO FINAL'),
                        const SizedBox(height: 8),
                        Text(
                          result!.format(currency),
                          style: Theme.of(context).textTheme.headlineLarge,
                        ),
                        const SizedBox(height: 16),
                        Text('Custo: ${base!.format(currency)}'),
                        Text(
                          'Sobra por unidade: ${difference! < 0 ? '−' : ''}${Money(difference.abs()).format(currency)}',
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Deste valor ainda precisa de tirar os gastos, como transporte e energia.',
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
}
