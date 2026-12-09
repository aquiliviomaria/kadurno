import 'package:flutter/material.dart';

import '../core/errors/app_error.dart';

String friendlyError(Object error) => error is AppError
    ? error.message
    : 'Não foi possível concluir. Os dados existentes foram preservados. Tente novamente.';

class Brand extends StatelessWidget {
  const Brand({super.key, this.large = false});
  final bool large;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Image.asset(
        'assets/branding/kadurno.png',
        width: large ? 52 : 36,
        height: large ? 52 : 36,
        excludeFromSemantics: true,
      ),
      const SizedBox(width: 12),
      Text(
        'Kadurno',
        style: large
            ? Theme.of(context).textTheme.headlineLarge
            : Theme.of(context).textTheme.titleLarge,
      ),
    ],
  );
}

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 16 : 24),
      child: child,
    ),
  );
}

class ErrorNotice extends StatelessWidget {
  const ErrorNotice(this.message, {super.key});
  final String? message;
  @override
  Widget build(BuildContext context) => message == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Semantics(
            liveRegion: true,
            child: Text(
              message!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        );
}

class EntryField extends StatelessWidget {
  const EntryField(
    this.controller,
    this.label, {
    super.key,
    this.secret = false,
    this.optional = false,
    this.maxLength = 120,
    this.hint,
    this.keyboardType,
  });
  final TextEditingController controller;
  final String label;
  final bool secret, optional;
  final int maxLength;
  final String? hint;
  final TextInputType? keyboardType;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: secret,
      maxLength: maxLength,
      autocorrect: !secret,
      enableSuggestions: !secret,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
        labelText: label,
        helperText: hint,
        helperMaxLines: 3,
        counterText: '',
      ),
      validator: (v) => !optional && (v == null || v.trim().isEmpty)
          ? 'Preencha este campo.'
          : null,
    ),
  );
}

const currencies = {
  'MZN': 'Metical (MT)',
  'USD': 'Dólar (USD)',
  'ZAR': 'Rand (ZAR)',
  'EUR': 'Euro (EUR)',
};
const roundings = {
  'cent': 'Duas casas decimais',
  'nearest': 'Inteiro mais próximo',
  'up': 'Inteiro acima',
  'down': 'Inteiro abaixo',
  'five': 'Múltiplo de 5',
  'ten': 'Múltiplo de 10',
};

Widget choiceField<T>({
  required String label,
  required T value,
  required Map<T, String> options,
  required ValueChanged<T> onChanged,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 16),
  child: DropdownButtonFormField<T>(
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: options.entries
        .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
        .toList(),
    onChanged: (v) {
      if (v != null) onChanged(v);
    },
  ),
);

class ModuleChoices extends StatelessWidget {
  const ModuleChoices({
    super.key,
    required this.commercial,
    required this.poultry,
    required this.finance,
    required this.onCommercial,
    required this.onPoultry,
    required this.onFinance,
  });
  final bool commercial, poultry, finance;
  final ValueChanged<bool> onCommercial, onPoultry, onFinance;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Loja ou banca'),
        subtitle: const Text('Produtos e vendas'),
        value: commercial,
        onChanged: onCommercial,
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Criação de frangos'),
        subtitle: const Text('Pintos, ração e cuidados'),
        value: poultry,
        onChanged: onPoultry,
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Dinheiro'),
        subtitle: const Text('Gastos, pagamentos e dívidas'),
        value: finance,
        onChanged: onFinance,
      ),
    ],
  );
}
