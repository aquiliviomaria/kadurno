import '../operations/operation_form.dart';
import 'photo_picker.dart';
import 'barcode_product_dialog.dart';
import 'unit_picker.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/components.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../app/providers.dart';
import '../../core/money/money.dart';
import '../../core/errors/app_error.dart';
import '../foundation/editors.dart';
import '../foundation/foundation_service.dart';
import 'media_tools.dart';
import 'product_thumbnail.dart';

class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key, this.category = ''});
  final String category;
  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  final search = TextEditingController();
  late Future<List<CatalogItem>> items;
  bool includeInactive = false;
  FoundationService get service => ref.read(foundationProvider);
  @override
  void initState() {
    super.initState();
    items = service.listProducts(includeInactive: true);
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void reload() => setState(() {
    items = service.listProducts(includeInactive: true);
  });
  Future<void> edit([CatalogItem? item, String barcode = '']) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          ProductEditor(service: service, item: item, initialBarcode: barcode),
    );
    if (mounted && service.signedIn) reload();
  }

  Future<void> scan() async {
    try {
      final code = await service.externalActivity(() => scanCode(context));
      if (!mounted || code == null || code.trim().isEmpty) return;
      final found = await service.findBarcode(code);
      if (!mounted) return;
      if (found == null) {
        if (service.can(Capability.products)) {
          await edit(null, code);
        } else {
          throw const AppError(
            'Produto não encontrado. Peça ao responsável para o registar.',
          );
        }
      } else {
        setState(() {
          search.text = found.product.name;
          includeInactive = !found.product.active;
        });
        if (await showBarcodeProduct(context, service, found) && mounted) {
          await context.push(
            '/shop/stock-intake?barcode=${Uri.encodeComponent(code)}',
          );
          if (mounted) reload();
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  Future<void> history(CatalogItem item) async {
    try {
      final changes = await service.productHistory(item.product.id);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          icon: const DialogEmblem(
            Icons.history_rounded,
            color: Color(0xFF3478F6),
          ),
          title: Text('Histórico · ${item.product.name}'),
          content: SizedBox(
            width: 520,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final change in changes)
                  ListTile(
                    title: Text(
                      Money(change.priceMinor)
                          .format(service.business!.currency),
                    ),
                    subtitle: Text(
                      '${change.reason}\n${change.createdAt.toLocal().toString().substring(0, 16)}',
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
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  Future<void> remove(CatalogItem item) async {
    if (await operationForm(
      context,
      'Apagar produto',
      [const OperationField('reason', 'Motivo')],
      (v) => service.deleteProduct(
        item.product.id,
        item.product.revision,
        v['reason']!,
      ),
      explanation: 'O produto deixa de estar à venda. O stock e o histórico ficam conservados.',
    )) {
      reload();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: const AppMenu(),
    bottomNavigationBar: const PrimaryNavigation(selected: '/products'),
    appBar: AppBar(
      leadingWidth: 56,
      leading: const AppNavigationLeading(),
      title: const Text('Produtos'),
      actions: [
        PopupMenuButton<String>(
          tooltip: 'Opções dos produtos',
          onSelected: (v) {
            if (v == 'inactive') {
              setState(() => includeInactive = !includeInactive);
            }
            if (v == 'refresh') reload();
            if (v == 'categories') context.push('/shop/categories');
            if (v == 'compare') context.push('/shop/compare');
          },
          itemBuilder: (_) => [
            PopupMenuItem(
              value: 'inactive',
              child: Text(
                includeInactive
                    ? 'Esconder desactivados'
                    : 'Mostrar desactivados',
              ),
            ),
            const PopupMenuItem(value: 'categories', child: Text('Categorias')),
            const PopupMenuItem(
              value: 'compare',
              child: Text('Comparar produtos'),
            ),
            const PopupMenuItem(
              value: 'refresh',
              child: Text('Actualizar lista'),
            ),
          ],
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Procurar produto',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: IconButton(
                          tooltip: 'Ler código de barras',
                          onPressed: scan,
                          icon: const Icon(Icons.qr_code_scanner),
                        ),
                      ),
                    ),
                    if (service.can(Capability.products)) ...[
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: () => edit(),
                        icon: const Icon(Icons.add),
                        label: const Text('Novo produto'),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: FutureBuilder<List<CatalogItem>>(
                  future: items,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Center(
                        child: Text(friendlyError(snapshot.error!)),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const ContentSkeleton();
                    }
                    final query = search.text.trim().toLowerCase();
                    final filtered = snapshot.data!
                        .where(
                          (item) =>
                              (includeInactive || item.product.active) &&
                              (widget.category.isEmpty ||
                                  item.category == widget.category) &&
                              '${item.product.name} ${item.category} ${item.product.code ?? ''} ${item.barcodes.join(' ')}'
                                  .toLowerCase()
                                  .contains(query),
                        )
                        .toList();
                    if (filtered.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          snapshot.data!.isEmpty
                              ? 'Ainda não há produtos. Toque em Novo produto para começar.'
                              : 'Nenhum produto corresponde à pesquisa.',
                        ),
                      );
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final item = filtered[index], p = item.product;
                        return Card(
                          child: ListTile(
                            onTap: service.can(Capability.products)
                                ? () => edit(item)
                                : null,
                            leading: ProductThumbnail(
                              photo: label(item.metadata, 'photo'),
                              name: p.name,
                              category: item.category,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            title: Text(
                              p.name,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            subtitle: Text(
                              '${Money(p.priceMinor).format(service.business!.currency)} / ${service.unitLabels[p.unit] ?? p.unit}${p.active ? '' : '\nDesactivado'}',
                              style: const TextStyle(
                                color: KadurnoTheme.success,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            trailing: service.can(Capability.products)
                                ? PopupMenuButton<String>(
                                    tooltip: 'Acções de ${p.name}',
                                    onSelected: (v) => v == 'edit'
                                        ? edit(item)
                                        : v == 'delete'
                                        ? remove(item)
                                        : history(item),
                                    itemBuilder: (_) => [
                                      if (service.isAdmin && p.active)
                                        const PopupMenuItem(
                                          value: 'delete',
                                          child: Text('Apagar produto'),
                                        ),
                                      PopupMenuItem(
                                        value: 'edit',
                                        child: Text('Editar produto'),
                                      ),
                                      PopupMenuItem(
                                        value: 'history',
                                        child: Text('Histórico de preços'),
                                      ),
                                    ],
                                  )
                                : null,
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class ProductEditor extends StatefulWidget {
  const ProductEditor({
    super.key,
    required this.service,
    this.item,
    this.initialBarcode = '',
  });
  final String initialBarcode;
  final FoundationService service;
  final CatalogItem? item;
  @override
  State<ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends State<ProductEditor> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.item?.product.name);
  late final category = TextEditingController(text: widget.item?.category);
  late final code = TextEditingController(text: widget.item?.product.code);
  late final barcode = TextEditingController(
    text: widget.item?.product.barcode ?? widget.initialBarcode,
  );
  late final description = TextEditingController(
    text: widget.item?.product.description,
  );
  late final cost = TextEditingController(
    text: widget.item == null
        ? ''
        : Money(widget.item!.product.costMinor).format('').trim(),
  );
  late final price = TextEditingController(
    text: widget.item == null
        ? ''
        : Money(widget.item!.product.priceMinor).format('').trim(),
  );
  late final aliases = TextEditingController(
    text:
        widget.item?.barcodes
            .where((c) => c != widget.item?.product.barcode)
            .join('\n') ??
        '',
  );
  final reason = TextEditingController();
  final initialQuantity = TextEditingController(text: '0');
  late final notes = TextEditingController(
    text: label(widget.item?.metadata ?? {}, 'notes'),
  );
  late final minimum = TextEditingController(
    text: quantityText(amount(widget.item?.metadata ?? {}, 'minimum')),
  );
  late final margin = TextEditingController(
    text: ((widget.item?.metadata['margin'] as int? ?? 500) / 100).toString(),
  );
  late String photo = label(widget.item?.metadata ?? {}, 'photo');
  late String unit = widget.item?.product.unit ?? 'unit';
  late bool active = widget.item?.product.active ?? true;
  List<BusinessRecord> suppliers = [];
  late String supplier = label(widget.item?.metadata ?? {}, 'supplier');
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    widget.service
        .records('contact')
        .then((rows) {
          if (mounted) setState(() => suppliers = rows);
        })
        .catchError((Object e) {
          if (mounted) setState(() => error = friendlyError(e));
        });
    if (widget.item == null) {
      widget.service
          .records('settings')
          .then((r) {
            if (mounted && r.isNotEmpty && margin.text == '5.0') {
              margin.text = Money(r.first.number('margin')).format('').trim();
            }
          })
          .catchError((Object e) {
            if (mounted) setState(() => error = friendlyError(e));
          });
    }
  }

  @override
  void dispose() {
    for (final c in [
      name,
      category,
      code,
      barcode,
      aliases,
      description,
      cost,
      price,
      reason,
      minimum,
      margin,
      initialQuantity,
      notes,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> readBarcode({bool additional = false}) async {
    try {
      final code = await widget.service.externalActivity(
        () => scanCode(context),
      );
      if (!mounted || code == null) return;
      setState(() {
        if (additional && barcode.text.isNotEmpty) {
          aliases.text = {
            ...aliases.text.split(RegExp(r'[\s,]+')).where((v) => v.isNotEmpty),
            code,
          }.join(', ');
        } else {
          barcode.text = code;
        }
      });
      final found = await widget.service.findBarcode(code);
      if (!mounted ||
          found == null ||
          found.product.id == widget.item?.product.id) {
        return;
      }
      if (await showBarcodeProduct(context, widget.service, found) && mounted) {
        final router = GoRouter.of(context);
        Navigator.pop(context);
        await router.push(
          '/shop/stock-intake?barcode=${Uri.encodeComponent(code)}',
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    }
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final found = barcode.text.trim().isEmpty
          ? null
          : await widget.service.findBarcode(barcode.text.trim());
      if (!mounted) return;
      if (found != null && found.product.id != widget.item?.product.id) {
        final add = await showBarcodeProduct(context, widget.service, found);
        if (add && mounted) {
          final router = GoRouter.of(context);
          final code = barcode.text.trim();
          Navigator.pop(context);
          await router.push(
            '/shop/stock-intake?barcode=${Uri.encodeComponent(code)}',
          );
        }
        return;
      }
      await widget.service.saveProduct(
        ProductInput(
          id: widget.item?.product.id,
          expectedRevision: widget.item?.product.revision,
          name: name.text,
          category: category.text,
          code: code.text,
          barcode: barcode.text,
          barcodes: aliases.text
              .split(RegExp(r'[,;\s]+'))
              .where((c) => c.isNotEmpty)
              .toList(),
          description: description.text,
          unit: unit,
          costMinor: Money.parse(cost.text).minor,
          priceMinor: Money.parse(price.text).minor,
          active: active,
          reason: reason.text,
          minimum: quantity(minimum.text),
          margin: Money.parse(margin.text).minor,
          photo: photo,
          initialQuantity: quantity(initialQuantity.text),
          notes: notes.text,
          supplier: supplier,
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: widget.item == null ? 'Novo produto' : 'Editar produto',
    busy: busy,
    onSave: save,
    error: error,
    child: Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFE2F4E9),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton.icon(
                  onPressed: busy ? null : () => readBarcode(),
                  icon: const Icon(Icons.qr_code_scanner),
                  label: Text(
                    barcode.text.isEmpty
                        ? 'Ler código com a câmara'
                        : 'Voltar a ler código',
                  ),
                ),
                if (barcode.text.isNotEmpty || aliases.text.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          barcode.text.isEmpty
                              ? 'Códigos adicionais lidos'
                              : 'Código lido: ${barcode.text}',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Limpar códigos lidos',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: busy
                            ? null
                            : () => setState(() {
                                barcode.clear();
                                aliases.clear();
                              }),
                      ),
                    ],
                  ),
                  TextButton.icon(
                    onPressed: busy
                        ? null
                        : () => readBarcode(additional: true),
                    icon: const Icon(Icons.add_a_photo_outlined),
                    label: const Text('Ler outro código deste produto'),
                  ),
                  if (aliases.text.isNotEmpty)
                    Text(
                      'Outros códigos: ${aliases.text}',
                      textAlign: TextAlign.center,
                    ),
                ] else
                  const Text(
                    'Sem código? Preencha os dados do produto.',
                    textAlign: TextAlign.center,
                  ),
              ],
            ),
          ),
          ListenableBuilder(
            listenable: Listenable.merge([name, category]),
            builder: (context, _) => Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 8, right: 12),
                  child: ProductThumbnail(
                    name: name.text,
                    category: category.text,
                    photo: photo,
                    size: 88,
                  ),
                ),
                Expanded(
                  child: Column(
                    children: [
                      EntryField(name, 'Nome do produto'),
                      EntryField(
                        category,
                        'Categoria',
                        optional: true,
                        maxLength: 80,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          PhotoPicker(
            value: photo,
            onChanged: (v) => setState(() => photo = v),
          ),
          const SizedBox(height: 16),
          FormPair(
            children: [
              if (widget.item == null &&
                  widget.service.can(Capability.inventory))
                EntryField(
                  initialQuantity,
                  'Quantidade inicial',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
              UnitPicker(
                service: widget.service,
                value: unit,
                label: 'Unidade',
                onChanged: (v) => setState(() => unit = v),
              ),
            ],
          ),
          FormPair(
            children: [
              EntryField(
                cost,
                'Quanto custou (${widget.service.business!.currency})',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                hint: 'Por ${widget.service.unitLabels[unit] ?? unit}.',
              ),
              EntryField(
                price,
                'Preço de venda (${widget.service.business!.currency})',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                hint: 'Por ${widget.service.unitLabels[unit] ?? unit}.',
              ),
            ],
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Ajudar a escolher o preço'),
            children: [
              EntryField(
                margin,
                'Lucro como parte do preço (%)',
                hint: 'Sugestão inicial: 5%. Pode alterar.',
              ),
              OutlinedButton(
                onPressed: () {
                  try {
                    final result = Money.parse(cost.text).withMargin(
                      Money.parse(margin.text).minor,
                      rounding: PriceRounding.values.byName(
                        widget.service.business!.rounding,
                      ),
                    );
                    setState(() => price.text = result.format('').trim());
                  } catch (e) {
                    setState(() => error = friendlyError(e));
                  }
                },
                child: const Text('Sugerir preço de venda'),
              ),
              const SizedBox(height: 16),
            ],
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Mais opções'),
            subtitle: const Text('Código, categoria e aviso de quantidade'),
            children: [
              choiceField(
                label: 'Fornecedor',
                value: supplier,
                options: {
                  '': 'Sem fornecedor',
                  for (final c in suppliers) c.id: c.text('name'),
                  if (supplier.isNotEmpty &&
                      !suppliers.any((c) => c.id == supplier))
                    supplier: 'Fornecedor registado',
                },
                onChanged: (v) => setState(() => supplier = v),
              ),

              EntryField(notes, 'Observações', optional: true, maxLength: 500),
              EntryField(
                code,
                'Código que usa na loja (opcional)',
                optional: true,
                maxLength: 64,
              ),
              EntryField(
                minimum,
                'Avisar quando restarem',
                hint: 'Quantidade na unidade de venda.',
              ),
              EntryField(
                description,
                'Descrição (opcional)',
                optional: true,
                maxLength: 500,
              ),
            ],
          ),
          if (widget.item != null) ...[
            EntryField(
              reason,
              'Porque mudou o preço?',
              optional: true,
              maxLength: 200,
              hint: 'Obrigatório se alterar custo ou preço.',
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Disponível para vender'),
              value: active,
              onChanged: widget.service.isAdmin
                  ? (v) => setState(() => active = v)
                  : null,
            ),
          ],
        ],
      ),
    ),
  );
}
