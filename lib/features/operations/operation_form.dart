import 'package:flutter/material.dart';

import '../../app/components.dart';
import '../foundation/editors.dart';

class OperationField {
  const OperationField(
    this.key,
    this.title, {
    this.initial = '',
    this.options,
    this.optional = false,
    this.hint,
    this.secret = false,
  });
  final String key, title, initial;
  final Map<String, String>? options;
  final bool optional, secret;
  final String? hint;
  bool get isDate => const {'due', 'expires', 'start', 'date'}.contains(key);
  TextInputType get keyboardType => switch (key) {
    'phone' => TextInputType.phone,
    'packs' || 'count' || 'birds' || 'everyDays' => TextInputType.number,
    'qty' ||
    'quantity' ||
    'size' ||
    'cost' ||
    'total' ||
    'paid' ||
    'value' ||
    'discount' => const TextInputType.numberWithOptions(decimal: true),
    _ => TextInputType.text,
  };
}

Future<bool> operationForm(
  BuildContext context,
  String title,
  List<OperationField> fields,
  Future<void> Function(Map<String, String>) save, {
  String? explanation,
}) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _OperationForm(title, fields, save, explanation),
    ) ??
    false;

class _OperationForm extends StatefulWidget {
  const _OperationForm(this.title, this.fields, this.save, this.explanation);
  final String title;
  final List<OperationField> fields;
  final Future<void> Function(Map<String, String>) save;
  final String? explanation;
  @override
  State<_OperationForm> createState() => _OperationFormState();
}

class _OperationFormState extends State<_OperationForm> {
  final form = GlobalKey<FormState>();
  late final controllers = {
    for (final f in widget.fields)
      f.key: TextEditingController(
        text: f.isDate ? displayDate(f.initial) : f.initial,
      ),
  };
  String displayDate(String iso) {
    final date = DateTime.tryParse(iso);
    if (date == null) return '';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  String savedValue(OperationField field) {
    final text = controllers[field.key]!.text.trim();
    if (!field.isDate || text.isEmpty) return text;
    final parts = text.split('/');
    return '${parts[2]}-${parts[1]}-${parts[0]}';
  }

  Future<void> chooseDate(OperationField field) async {
    final current = DateTime.tryParse(savedValue(field)) ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(current.year < 1900 ? current.year : 1900),
      lastDate: DateTime(current.year > 2200 ? current.year : 2200, 12, 31),
      helpText: field.title,
      cancelText: 'Cancelar',
      confirmText: 'Escolher',
    );
    if (date != null && mounted) {
      setState(
        () =>
            controllers[field.key]!.text = displayDate(date.toIso8601String()),
      );
    }
  }

  bool busy = false;
  String? error;
  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.save({
        for (final field in widget.fields) field.key: savedValue(field),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: widget.title,
    busy: busy,
    onSave: save,
    error: error,
    child: Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.explanation != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Text(widget.explanation!),
            ),
          for (final f in widget.fields)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: f.options != null
                  ? DropdownButtonFormField<String>(
                      initialValue: f.initial,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: f.title),
                      items: f.options!.entries
                          .map(
                            (e) => DropdownMenuItem(
                              value: e.key,
                              child: Text(
                                e.value,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: busy
                          ? null
                          : (v) => controllers[f.key]!.text = v ?? '',
                      validator: (v) => !f.optional && (v == null || v.isEmpty)
                          ? 'Seleccione uma opção.'
                          : null,
                    )
                  : TextFormField(
                      controller: controllers[f.key],
                      keyboardType: f.keyboardType,
                      readOnly: f.isDate,
                      onTap: f.isDate ? () => chooseDate(f) : null,
                      obscureText: f.secret,
                      enabled: !busy,
                      decoration: InputDecoration(
                        labelText: f.title,
                        helperText: f.isDate
                            ? 'Toque para escolher a data.'
                            : f.hint,
                        helperMaxLines: 3,
                        suffixIcon: f.isDate
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (f.optional &&
                                      controllers[f.key]!.text.isNotEmpty)
                                    IconButton(
                                      tooltip: 'Retirar data',
                                      onPressed: () => setState(
                                        () => controllers[f.key]!.clear(),
                                      ),
                                      icon: const Icon(Icons.clear),
                                    ),
                                  const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: Icon(Icons.calendar_month_outlined),
                                  ),
                                ],
                              )
                            : null,
                      ),
                      validator: (v) => !f.optional && (v ?? '').trim().isEmpty
                          ? 'Preencha este campo.'
                          : null,
                    ),
            ),
        ],
      ),
    ),
  );
}
