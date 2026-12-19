export 'skeleton.dart';

import 'package:flutter/material.dart';

import 'motion.dart';

import '../core/errors/app_error.dart';

String friendlyError(Object error) => error is AppError
    ? error.message
    : 'Não foi possível concluir. Os dados existentes foram preservados. Tente novamente.';

class DialogEmblem extends StatelessWidget {
  const DialogEmblem(
    this.icon, {
    super.key,
    this.color = const Color(0xFF168A57),
  });
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 58,
      height: 58,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(color, Colors.white, .2)!, color],
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: .2),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Icon(icon, color: Colors.white, size: 28),
    ),
  );
}

class Brand extends StatelessWidget {
  const Brand({super.key, this.large = false});
  final bool large;
  @override
  Widget build(BuildContext context) {
    final logo = Image.asset(
      'assets/illustrations/basket-mark.png',
      width: large ? 76 : 32,
      height: large ? 76 : 32,
      excludeFromSemantics: true,
    );
    final word = Text(
      'Kadurno',
      style: TextStyle(
        color: const Color(0xFF185345),
        fontSize: large ? 42 : 25,
        fontWeight: FontWeight.w800,
        letterSpacing: -1.2,
      ),
    );
    return large
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              MotionIllustration(child: logo),
              const SizedBox(height: 6),
              word,
            ],
          )
        : word;
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => MotionEntrance(
    child: Card(
      child: Padding(
        padding: EdgeInsets.all(
          MediaQuery.sizeOf(context).width < 600 ? 16 : 24,
        ),
        child: child,
      ),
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
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.error
                    .withValues(alpha: .08),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    color: Theme.of(context).colorScheme.error,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      message!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ],
              ),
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
    padding: const EdgeInsets.only(top: 4, bottom: 20),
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
        floatingLabelBehavior: FloatingLabelBehavior.always,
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

/// Compact pairs become a single column when text or available width needs it.
class FormPair extends StatelessWidget {
  const FormPair({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.maxWidth < 280 ||
          MediaQuery.textScalerOf(context).scale(14) > 19) {
        return Column(children: children);
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(child: children[i]),
          ],
        ],
      );
    },
  );
}
