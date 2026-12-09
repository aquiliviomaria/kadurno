import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/components.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../app/providers.dart';
import '../../core/money/money.dart';
import '../foundation/editors.dart';
import '../foundation/foundation_service.dart';
import 'media_tools.dart';

class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key});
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
  Future<void> edit([CatalogItem? item]) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ProductEditor(service: service, item: item),
    );
    if (mounted && service.signedIn) reload();
  }

  Future<void> history(CatalogItem item) async {
    try {
      final changes = await service.productHistory(item.product.id);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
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

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: const PrimaryNavigation(selected: '/products'),
    appBar: AppBar(
      title: const Text('Produtos'),
      actions: [
        PopupMenuButton<String>(
          tooltip: 'Opções dos produtos',
          onSelected: (v) {
            if (v == 'inactive') {
              setState(() => includeInactive = !includeInactive);
            }
            if (v == 'refresh') reload();
            if (v == 'pricing') context.push('/pricing');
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
            const PopupMenuItem(
              value: 'pricing',
              child: Text('Ajudar a escolher o preço'),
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
                      decoration: const InputDecoration(
                        labelText: 'Procurar produto',
                        prefixIcon: Icon(Icons.search),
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
                      return const Center(child: CircularProgressIndicator());
                    }
                    final query = search.text.trim().toLowerCase();
                    final filtered = snapshot.data!
                        .where(
                          (item) =>
                              (includeInactive || item.product.active) &&
                              '${item.product.name} ${item.category} ${item.product.code ?? ''} ${item.product.barcode ?? ''}'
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
                            leading: label(item.metadata, 'photo').isEmpty
                                ? const CircleAvatar(
                                    backgroundColor: Color(0xFFE2F3EC),
                                    child: Icon(
                                      Icons.shopping_basket_outlined,
                                      color: KadurnoTheme.green,
                                    ),
                                  )
                                : ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Image.memory(
                                      base64Decode(
                                        label(item.metadata, 'photo'),
                                      ),
                                      width: 52,
                                      height: 52,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => const Icon(
                                        Icons.broken_image_outlined,
                                      ),
                                    ),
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
                              '${Money(p.priceMinor).format(service.business!.currency)} / ${productUnits[p.unit]}${p.active ? '' : '\nDesactivado'}',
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
                                        : history(item),
                                    itemBuilder: (_) => const [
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
  const ProductEditor({super.key, required this.service, this.item});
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
    text: widget.item?.product.barcode,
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
  final reason = TextEditingController();
  late final minimum = TextEditingController(
    text: quantityText(amount(widget.item?.metadata ?? {}, 'minimum')),
  );
  late final margin = TextEditingController(
    text: ((widget.item?.metadata['margin'] as int? ?? 500) / 100).toString(),
  );
  late String photo = label(widget.item?.metadata ?? {}, 'photo');
  late String unit = widget.item?.product.unit ?? 'unit';
  late bool active = widget.item?.product.active ?? true;
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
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
      description,
      cost,
      price,
      reason,
      minimum,
      margin,
    ]) {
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
      await widget.service.saveProduct(
        ProductInput(
          id: widget.item?.product.id,
          expectedRevision: widget.item?.product.revision,
          name: name.text,
          category: category.text,
          code: code.text,
          barcode: barcode.text,
          description: description.text,
          unit: unit,
          costMinor: Money.parse(cost.text).minor,
          priceMinor: Money.parse(price.text).minor,
          active: active,
          reason: reason.text,
          minimum: quantity(minimum.text),
          margin: Money.parse(margin.text).minor,
          photo: photo,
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
          EntryField(name, 'Nome do produto'),
          choiceField(
            label: 'Como vende este produto?',
            value: unit,
            options: productUnits,
            onChanged: (v) => setState(() => unit = v),
          ),
          EntryField(
            cost,
            'Quanto custou (${widget.service.business!.currency})',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            hint: 'Por ${productUnits[unit]}.',
          ),
          EntryField(
            price,
            'Preço de venda (${widget.service.business!.currency})',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Fotografia (opcional)'),
            children: [
              if (photo.isNotEmpty)
                Image.memory(
                  base64Decode(photo),
                  height: 120,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) =>
                      const Text('Fotografia indisponível'),
                ),
              Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: () async {
                      try {
                        final result = await widget.service.externalActivity(
                          () => pickProductPhoto(),
                        );
                        if (mounted && result != null) {
                          setState(() => photo = result);
                        }
                      } catch (e) {
                        if (mounted) setState(() => error = friendlyError(e));
                      }
                    },
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Escolher fotografia'),
                  ),
                  if (Platform.isAndroid || Platform.isIOS)
                    TextButton.icon(
                      onPressed: () async {
                        try {
                          final result = await widget.service.externalActivity(
                            () => pickProductPhoto(camera: true),
                          );
                          if (mounted && result != null) {
                            setState(() => photo = result);
                          }
                        } catch (e) {
                          if (mounted) setState(() => error = friendlyError(e));
                        }
                      },
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Tirar fotografia'),
                    ),
                  if (photo.isNotEmpty)
                    TextButton(
                      onPressed: () => setState(() => photo = ''),
                      child: const Text('Retirar fotografia'),
                    ),
                ],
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
            title: const Text('Mais detalhes'),
            subtitle: const Text('Código, categoria e aviso de quantidade'),
            children: [
              EntryField(
                category,
                'Categoria (opcional)',
                optional: true,
                maxLength: 80,
              ),
              EntryField(
                code,
                'Código que usa na loja (opcional)',
                optional: true,
                maxLength: 64,
              ),
              EntryField(
                barcode,
                'Código de barras (opcional)',
                optional: true,
                maxLength: 128,
              ),
              TextButton.icon(
                onPressed: () async {
                  final code = await scanCode(context);
                  if (mounted && code != null) barcode.text = code;
                },
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Ler código de barras / QR'),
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
              onChanged: (v) => setState(() => active = v),
            ),
          ],
        ],
      ),
    ),
  );
}
