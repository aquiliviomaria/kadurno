import 'package:flutter/material.dart';

import '../../app/components.dart';
import '../foundation/foundation_service.dart';
import '../operations/operation_form.dart';

class UnitPicker extends StatefulWidget {
  const UnitPicker({
    super.key,
    required this.service,
    required this.value,
    required this.onChanged,
    this.label = 'Unidade de medida',
  });
  final FoundationService service;
  final String value, label;
  final ValueChanged<String> onChanged;
  @override
  State<UnitPicker> createState() => _UnitPickerState();
}

class _UnitPickerState extends State<UnitPicker> {
  Future<void> create() async {
    String? id;
    final s = widget.service;
    if (await operationForm(
          context,
          'Criar unidade',
          [
            const OperationField('name', 'Nome da unidade'),
            const OperationField('symbol', 'Símbolo'),
            const OperationField(
              'category',
              'Categoria (opcional)',
              optional: true,
            ),
            OperationField(
              'base',
              'Equivale a uma unidade existente?',
              initial: '',
              optional: true,
              options: {'': 'Unidade independente', ...s.unitLabels},
            ),
            const OperationField(
              'factor',
              'Quantidade na unidade base',
              initial: '1',
              hint: 'Exemplo: saco de 25 kg → base Quilograma e quantidade 25.',
            ),
            const OperationField(
              'fractional',
              'Aceita quantidades com vírgula?',
              initial: 'yes',
              options: {'yes': 'Sim', 'no': 'Não, só unidades inteiras'},
            ),
          ],
          (v) async {
            id = await s.saveUnit(
              name: v['name']!,
              symbol: v['symbol']!,
              category: v['category']!,
              base: v['base']!,
              factor: v['factor']!,
              fractional: v['fractional'] == 'yes',
            );
          },
        ) &&
        mounted) {
      setState(() {});
      widget.onChanged(id!);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      choiceField(
        label: widget.label,
        value: widget.value,
        options: widget.service.unitLabels,
        onChanged: widget.onChanged,
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: create,
          icon: const Icon(Icons.add),
          label: const Text('Criar unidade'),
        ),
      ),
    ],
  );
}
