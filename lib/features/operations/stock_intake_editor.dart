import 'package:flutter/material.dart';

import '../../app/components.dart';
import '../../core/money/money.dart';
import '../../core/errors/app_error.dart';
import '../foundation/editors.dart';
import '../foundation/foundation_service.dart';
import '../products/photo_picker.dart';
import '../products/product_thumbnail.dart';
import '../products/unit_picker.dart';
import 'stock_intake_draft.dart';

class StockIntakeEditor extends StatefulWidget {
  const StockIntakeEditor({
    super.key,
    required this.service,
    required this.line,
  });
  final FoundationService service;
  final IntakeDraftLine line;
  @override
  State<StockIntakeEditor> createState() => _StockIntakeEditorState();
}

class _StockIntakeEditorState extends State<StockIntakeEditor> {
  late final line = widget.line.copy();
  late final name = TextEditingController(text: line.name);
  late final category = TextEditingController(text: line.category);
  late final qty = TextEditingController(text: quantityText(line.quantity));
  late final goods = TextEditingController(
    text: Money(line.goods).format('').trim(),
  );
  late final extra = TextEditingController(
    text: Money(line.extra).format('').trim(),
  );
  late final margin = TextEditingController(
    text: Money(line.margin).format('').trim(),
  );
  late final price = TextEditingController(
    text: line.salePrice == 0 && line.item == null
        ? ''
        : Money(line.salePrice).format('').trim(),
  );
  String? error;
  FoundationService get s => widget.service;
  @override
  void dispose() {
    for (final c in [name, category, qty, goods, extra, margin, price]) {
      c.dispose();
    }
    super.dispose();
  }

  PriceQuote quote() {
    final q = convertMeasure(
      quantity(qty.text),
      s.unitDefinition(line.purchaseUnit),
      s.unitDefinition(line.saleUnit),
    );
    final m = Money.parse(margin.text).minor;
    if (m >= 10000) throw const AppError('A margem deve ser inferior a 100%.');
    return priceQuote(
      totalMinor: Money.parse(goods.text).minor + Money.parse(extra.text).minor,
      quantityMilli: q,
      basisPoints: m,
      rounding: PriceRounding.cent,
    );
  }

  void save() {
    try {
      FoundationService.requiredText(name.text, 'Nome');
      final calculation = quote();
      line.name = name.text.trim();
      line.category = category.text.trim();
      line.quantity = quantity(qty.text);
      line.goods = Money.parse(goods.text).minor;
      line.extra = Money.parse(extra.text).minor;
      line.margin = Money.parse(margin.text).minor;
      line.salePrice = price.text.trim().isEmpty
          ? calculation.recommended.minor
          : Money.parse(price.text).minor;
      Navigator.pop(context, line);
    } catch (e) {
      setState(() => error = friendlyError(e));
    }
  }

  Widget number(
    TextEditingController controller,
    String label, {
    bool optional = false,
  }) => EntryField(
    controller,
    label,
    optional: optional,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
  );
  @override
  Widget build(BuildContext context) => EditorFrame(
    title: line.item == null ? 'Novo produto nesta entrada' : line.name,
    busy: false,
    onSave: save,
    error: error,
    child: Column(
      children: [
        if (line.item == null) ...[
          PhotoPicker(
            value: line.photo,
            onChanged: (v) => setState(() => line.photo = v),
          ),
          EntryField(name, 'Nome do produto'),
          EntryField(category, 'Categoria', optional: true),
          Text('Código: ${line.barcodes.firstOrNull ?? 'Sem código'}'),
          UnitPicker(
            service: s,
            value: line.saleUnit,
            label: 'Unidade de venda',
            onChanged: (v) => setState(() {
              line.saleUnit = v;
              line.purchaseUnit = v;
            }),
          ),
        ] else
          ListTile(
            leading: ProductThumbnail(
              name: line.name,
              category: line.category,
              photo: line.photo,
            ),
            title: Text(line.name),
            subtitle: Text(
              'Venda: ${s.unitLabels[line.saleUnit]} · ${Money(line.item!.product.priceMinor).format('MZN')}',
            ),
          ),
        number(qty, 'Quantidade adquirida'),
        UnitPicker(
          key: ValueKey(line.saleUnit),
          service: s,
          value: line.purchaseUnit,
          label: 'Unidade de compra / leitura',
          onChanged: (v) => setState(() => line.purchaseUnit = v),
        ),
        number(goods, 'Preço total de compra (MT)'),
        number(extra, 'Custos adicionais (MT)'),
        number(margin, 'Margem desejada (%)'),
        ListenableBuilder(
          listenable: Listenable.merge([qty, goods, extra, margin]),
          builder: (context, _) {
            try {
              final q = quote();
              return SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Custo por ${s.unitLabels[line.saleUnit]}: ${q.unitCost.format('MZN')}',
                    ),
                    Text('Preço recomendado: ${q.recommended.format('MZN')}'),
                    const Text(
                      'Margem sobre o preço de venda. Custos adicionais incluídos.',
                    ),
                    if (line.item == null || s.can(Capability.products))
                      TextButton(
                        onPressed: () {
                          price.text = q.recommended.format('').trim();
                          setState(() => line.updatePrice = true);
                        },
                        child: const Text('Usar preço recomendado'),
                      ),
                  ],
                ),
              );
            } catch (_) {
              return const Text(
                'Preencha quantidade, custos e margem para calcular.',
              );
            }
          },
        ),
        if (line.item == null || s.can(Capability.products)) ...[
          number(price, 'Preço de venda manual (opcional)', optional: true),
          if (line.item != null)
            CheckboxListTile(
              value: line.updatePrice,
              title: const Text('Actualizar preço de venda do produto'),
              onChanged: (v) => setState(() => line.updatePrice = v ?? false),
            ),
        ],
        const Text(
          'Esta linha só altera o stock quando confirmar toda a entrada.',
        ),
      ],
    ),
  );
}
