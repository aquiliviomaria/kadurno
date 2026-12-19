import 'package:flutter/material.dart';

import '../../app/components.dart';
import '../../app/theme.dart';
import '../../core/errors/app_error.dart';
import '../../core/money/money.dart';
import '../foundation/editors.dart';
import '../foundation/foundation_service.dart';

class CheckoutSheet extends StatefulWidget {
  const CheckoutSheet({
    super.key,
    required this.service,
    required this.total,
    required this.lines,
    required this.storeId,
    this.flockId,
    this.flockRevision,
    this.birdCount = 0,
  });
  final FoundationService service;
  final String storeId;
  final String? flockId;
  final int? flockRevision;
  final int birdCount;
  final int total;
  final List<SaleLine> lines;
  @override
  State<CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<CheckoutSheet> {
  final discount = TextEditingController(text: '0'),
      name = TextEditingController(),
      phone = TextEditingController();
  late final amounts = {
    for (final m in paymentMethods.keys)
      m: TextEditingController(
        text: m == 'cash' ? Money(widget.total).format('').trim() : '0',
      ),
  };
  List<BusinessRecord> contacts = [];
  String mode = 'cash', contact = '', settlement = 'full';
  DateTime? due;
  bool busy = false, loading = true, newContact = false, committed = false;
  String? error;
  @override
  void initState() {
    super.initState();
    widget.service
        .records('contact')
        .then((v) {
          if (mounted) {
            setState(() {
              contacts = v;
              loading = false;
            });
          }
        })
        .catchError((Object e) {
          if (mounted) {
            setState(() {
              error = friendlyError(e);
              loading = false;
            });
          }
        });
  }

  @override
  void dispose() {
    for (final c in [discount, name, phone, ...amounts.values]) {
      c.dispose();
    }
    super.dispose();
  }

  int parse(String s) {
    try {
      return Money.parse(s).minor;
    } catch (_) {
      return 0;
    }
  }

  int get net => (widget.total - parse(discount.text)).clamp(0, Money.maxMinor);
  int get tendered => settlement == 'credit'
      ? 0
      : mode == 'mixed'
      ? amounts.values.fold(0, (n, c) => n + parse(c.text))
      : parse(amounts[mode]!.text);
  String money(int n) => Money(n).format(widget.service.business!.currency);
  Future<void> save() async {
    if (busy || loading || committed) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final parts = settlement == 'credit'
          ? [const SalePayment('cash', 0)]
          : [
              for (final e in amounts.entries)
                if (mode == 'mixed' || mode == e.key)
                  SalePayment(e.key, Money.parse(e.value.text).minor),
            ];
      final paid = parts.fold<int>(0, (n, p) => n + p.amount);
      if (settlement == 'full' && paid < net) {
        throw const AppError(
          'Para deixar um saldo em dívida, escolha Pagar uma parte.',
        );
      }
      if (settlement == 'partial' && (paid <= 0 || paid >= net)) {
        throw const AppError(
          'O pagamento parcial deve ser maior que zero e menor que o total.',
        );
      }
      if (paid < net && !newContact && contact.isEmpty) {
        throw const AppError(
          'Escolha um cliente ou escreva o nome de um novo cliente.',
        );
      }
      if (newContact) {
        contact = await widget.service.saveContact(
          name: name.text,
          phone: phone.text,
        );
        newContact = false;
      }
      String id;
      if (widget.flockId != null) {
        await widget.service.flockEvent(
          widget.flockId!,
          kind: 'sale',
          expectedRevision: widget.flockRevision,
          count: widget.birdCount,
          value: net,
          paid: paid.clamp(0, net),
          contact: contact,
          method: mode,
          due: due?.toIso8601String().substring(0, 10) ?? '',
        );
        id = widget.flockId!;
      } else {
        id = await widget.service.sell(
          lines: widget.lines,
          establishment: widget.storeId,
          paid: paid,
          payments: parts,
          discount: Money.parse(discount.text).minor,
          contact: contact,
          due: due?.toIso8601String().substring(0, 10) ?? '',
        );
      }
      committed = true;
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted && !committed) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: 'Receber pagamento',
    busy: busy || loading,
    onSave: save,
    error: error,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Total: ${money(net)}',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 16),
        if (widget.flockId == null)
          TextField(
            controller: discount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Desconto total'),
          ),
        const SizedBox(height: 16),
        choiceField(
          label: 'Tipo de pagamento',
          value: settlement,
          options: const {
            'full': 'Pagar agora',
            'partial': 'Pagar uma parte',
            'credit': 'Ficar em dívida',
          },
          onChanged: (v) => setState(() {
            settlement = v;
            for (final c in amounts.values) {
              c.text = '0';
            }
            if (v == 'full') {
              amounts[mode == 'mixed' ? 'cash' : mode]!.text = Money(net)
                  .format('')
                  .trim();
            }
          }),
        ),
        if (settlement != 'credit')
          choiceField(
            label: 'Forma de pagamento',
            value: mode,
            options: {
              ...paymentMethods,
              if (widget.flockId == null) 'mixed': 'Pagamentos mistos',
            },
            onChanged: (v) => setState(() {
              mode = v;
              if (settlement == 'full') {
                for (final c in amounts.values) {
                  c.text = '0';
                }
                amounts[v == 'mixed' ? 'cash' : v]!.text = Money(net)
                    .format('')
                    .trim();
              }
            }),
          ),
        for (final e in amounts.entries)
          if (settlement != 'credit' && (mode == 'mixed' || mode == e.key))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(
                controller: e.value,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: mode == 'mixed'
                      ? '${paymentMethods[e.key]} · valor'
                      : 'Valor entregue pelo cliente',
                ),
              ),
            ),
        Card(
          color: (tendered < net ? KadurnoTheme.debt : KadurnoTheme.success)
              .withValues(alpha: .08),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Recebido: ${money(tendered > net ? net : tendered)}'),
                Text(
                  tendered < net
                      ? 'Falta pagar: ${money(net - tendered)}'
                      : 'Troco: ${money(tendered - net)}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (tendered < net)
          const Text('O valor em falta será registado como dívida do cliente.'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Novo cliente'),
          value: newContact,
          onChanged: (v) => setState(() => newContact = v),
        ),
        if (newContact) ...[
          EntryField(name, 'Nome do cliente'),
          EntryField(
            phone,
            'Contacto (opcional)',
            optional: true,
            keyboardType: TextInputType.phone,
          ),
        ] else
          choiceField(
            label: tendered < net
                ? 'Cliente que fica a dever'
                : 'Cliente (opcional)',
            value: contact,
            options: {
              '': 'Escolher cliente',
              for (final c in contacts) c.id: c.text('name'),
              if (contact.isNotEmpty && !contacts.any((c) => c.id == contact))
                contact: name.text,
            },
            onChanged: (v) => setState(() => contact = v),
          ),
        if (tendered < net)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Data prevista (opcional)'),
            subtitle: Text(
              due == null
                  ? 'Sem data combinada'
                  : '${due!.day}/${due!.month}/${due!.year}',
            ),
            trailing: const Icon(Icons.calendar_month_outlined),
            onTap: () async {
              final date = await showDatePicker(
                context: context,
                firstDate: DateTime(2000),
                lastDate: DateTime(2200),
                initialDate: due ?? DateTime.now(),
              );
              if (date != null && mounted) setState(() => due = date);
            },
          ),
      ],
    ),
  );
}
