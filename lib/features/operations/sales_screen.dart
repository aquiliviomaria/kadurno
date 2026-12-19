import 'sale_draft.dart';
import '../../app/motion.dart';
import '../contacts/contact_actions.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/components.dart';
import '../../app/theme.dart';
import '../../app/navigation.dart';
import '../../app/providers.dart';
import '../../core/money/money.dart';
import '../../core/errors/app_error.dart';
import '../foundation/foundation_service.dart';
import '../products/inline_scanner.dart';
import '../products/catalog_screen.dart';
import '../products/product_thumbnail.dart';
import '../data/receipt.dart';
import 'operation_form.dart';
import 'checkout_sheet.dart';

class SalesScreen extends ConsumerStatefulWidget {
  const SalesScreen({super.key});
  @override
  ConsumerState<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends ConsumerState<SalesScreen> {
  FoundationService get service => ref.read(foundationProvider);
  final search = TextEditingController();
  late final scope =
      '${service.business!.id}/${service.currentUser!.id}/${service.selectedEstablishmentId}';
  late final storeId = service.selectedEstablishmentId;
  late final draft = ref
      .read(saleDraftsProvider)
      .putIfAbsent(scope, SaleDraft.new);
  Map<String, int> get cart => draft.quantities;
  Map<String, int> get prices => draft.prices;
  bool loaded = false,
      showCart = false,
      checkingOut = false,
      drawerOpen = false;
  String category = '';
  bool compactItems = false, cartOpen = false;
  StateSetter? cartModalSetState;
  void updateCartModal() => cartModalSetState?.call(() {});
  bool get sameScope =>
      scope ==
      '${service.business!.id}/${service.currentUser!.id}/${service.selectedEstablishmentId}';
  bool checkScope() {
    if (sameScope) return true;
    notice(
      const AppError(
        'A loja seleccionada mudou. Volte ao início e abra uma venda nessa loja. O carrinho anterior foi conservado.',
      ),
    );
    return false;
  }

  List<CatalogItem> products = [];
  List<Json> stock = [];
  late Future<void> loading;
  @override
  void initState() {
    super.initState();
    storeId;
    draft;
    loading = load();
  }

  Future<void> load() async {
    final s = service;
    try {
      final p = await s.listProducts(includeInactive: true);
      if (!mounted) return;
      final q = await s.stock();
      if (mounted) {
        setState(() {
          products = p;
          stock = q;
          loaded = true;
        });
      }
    } catch (_) {
      if (mounted) rethrow;
    }
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  int price(CatalogItem p) => prices[p.product.id] ?? p.product.priceMinor;
  int get total => cart.entries.fold(0, (n, e) {
    final p = products.where((p) => p.product.id == e.key).firstOrNull;
    return n + (p == null ? 0 : proportional(price(p), e.value, 1000));
  });
  String money(int n) => Money(n).format(service.business!.currency);
  int available(String id) =>
      amount(stock.where((r) => r['id'] == id).firstOrNull ?? {}, 'quantity');
  void notice(Object e) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(friendlyError(e))));
  }

  void increment(CatalogItem p, int delta) {
    if (!checkScope()) return;
    final next = (cart[p.product.id] ?? 0) + delta;
    if (next > available(p.product.id)) {
      notice(const AppError('Não há quantidade suficiente.'));
      return;
    }
    setState(() {
      if (next <= 0) {
        cart.remove(p.product.id);
        prices.remove(p.product.id);
      } else {
        cart[p.product.id] = next;
      }
    });
    updateCartModal();
  }

  Future<void> edit(CatalogItem item, {bool adding = false}) async {
    if (!checkScope()) return;
    final p = item.product;
    var chosenUnit = p.unit;
    if (await operationForm(
          context,
          p.name,
          [
            OperationField(
              'qty',
              'Quantidade',
              initial: quantityText(adding ? 1000 : (cart[p.id] ?? 1000)),
              hint:
                  '${quantityText(available(p.id) - (adding ? (cart[p.id] ?? 0) : 0))} ${service.unitDefinition(p.unit).symbol} disponíveis',
            ),
            OperationField(
              'unit',
              'Unidade',
              initial: p.unit,
              options: {
                for (final u in service.units.where(
                  (u) => u.category == service.unitDefinition(p.unit).category,
                ))
                  u.id: u.name,
              },
            ),
            if (service.can(Capability.products))
              OperationField(
                'cost',
                'Preço por ${service.unitLabels[p.unit]}',
                initial: Money(price(item)).format('').trim(),
                advanced: true,
              ),
          ],
          (v) async {
            chosenUnit = v['unit']!;
            final selected = convertMeasure(
              quantity(v['qty']!),
              service.unitDefinition(chosenUnit),
              service.unitDefinition(p.unit),
            );
            if (selected <= 0) {
              throw const AppError('A quantidade deve ser maior que zero.');
            }
            final qty = selected + (adding ? (cart[p.id] ?? 0) : 0);
            if (qty > available(p.id)) {
              throw const AppError(
                'Não há quantidade suficiente para esta venda.',
              );
            }
            final newPrice = v.containsKey('cost')
                ? Money.parse(v['cost']!).minor
                : null;
            cart[p.id] = qty;
            if (newPrice != null) prices[p.id] = newPrice;
          },
        ) &&
        mounted) {
      setState(() {
        showCart = true;
        search.clear();
      });
      updateCartModal();
    }
  }

  Future<String> acceptScan(String code) async {
    if (!mounted || !checkScope()) {
      throw const AppError('Verifique a loja seleccionada.');
    }
    final p = products
        .where(
          (p) =>
              p.product.active &&
              (p.matchesBarcode(code) || p.product.code == code),
        )
        .firstOrNull;
    if (p == null) {
      final create = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          icon: const DialogEmblem(
            Icons.shopping_cart_rounded,
            color: Color(0xFF168A57),
          ),
          title: const Text('Produto não encontrado'),
          content: Text(
            'Código: $code. Tente novamente ou pesquise pelo nome.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Tentar outro código'),
            ),
            if (service.can(Capability.products))
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Registar produto'),
              ),
          ],
        ),
      );
      if (create == true && mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => ProductEditor(service: service, initialBarcode: code),
        );
        await load();
      }
      return 'Produto não adicionado. Leia um produto registado ou pesquise.';
    }
    await edit(p, adding: true);
    return '${p.product.name}: ${quantityText(cart[p.product.id] ?? 0)} ${service.unitLabels[p.product.unit]} na venda';
  }

  Future<void> checkout() async {
    if (checkingOut || !checkScope() || cart.isEmpty) return;
    setState(() => checkingOut = true);
    String? id;
    try {
      id = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => CheckoutSheet(
          storeId: storeId!,
          service: service,
          total: total,
          lines: [
            for (final e in cart.entries)
              SaleLine(e.key, e.value, unitPrice: prices[e.key]),
          ],
        ),
      );
    } finally {
      if (mounted) setState(() => checkingOut = false);
    }
    if (id == null || !mounted) return;
    final s = service;
    setState(() {
      cart.clear();
      prices.clear();
      showCart = false;
      loading = load();
    });
    final sales = await s.records('sale');
    final sale = sales.firstWhere((r) => r.id == id);
    final contacts = await s.records('contact');
    final buyer = contacts
        .where((c) => c.id == sale.text('contact'))
        .firstOrNull;
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        icon: const ActionMotion(kind: 'sale', label: 'Venda guardada'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Total: ${money(sale.number('total'))}'),
            Text('Recebido: ${money(sale.number('paid'))}'),
            Text('Troco: ${money(sale.number('change'))}'),
            if (buyer != null && buyer.text('phone').isNotEmpty)
              ContactActions(
                service: s,
                phone: buyer.text('phone'),
                message:
                    'Olá, ${buyer.text('name')}. Obrigado pela compra! O total da tua compra foi de ${money(sale.number('total'))}.',
              ),
            Text(
              'Dívida: ${money(sale.number('total') - sale.number('paid'))}',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              try {
                await exportSaleReceipt(s, sale);
              } catch (e) {
                if (mounted) notice(e);
              }
            },
            child: const Text('Guardar comprovativo PDF'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Nova venda'),
          ),
        ],
      ),
    );
  }

  Widget photo(CatalogItem p, {double size = 48}) => ProductThumbnail(
    photo: label(p.metadata, 'photo'),
    name: p.product.name,
    category: p.category,
    size: size,
  );
  Future<void> openCart() async {
    if (!loaded || checkingOut || cartOpen) return;
    setState(() => cartOpen = true);
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) {
            cartModalSetState = update;
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.sizeOf(ctx).height * .78,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Carrinho',
                              style: Theme.of(ctx).textTheme.titleLarge,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Fechar carrinho',
                            onPressed: () => Navigator.pop(ctx),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                      Expanded(
                        child: SingleChildScrollView(child: cartPanel()),
                      ),
                      Text(
                        'Total: ${money(total)}',
                        style: Theme.of(ctx).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: cart.isEmpty
                              ? null
                              : () {
                                  Navigator.pop(ctx);
                                  checkout();
                                },
                          child: const Text('Continuar para pagamento'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );
    } finally {
      cartModalSetState = null;
      if (mounted) setState(() => cartOpen = false);
    }
  }

  Widget cartPanel() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          'Produtos seleccionados (${cart.length})',
          style: Theme.of(context).textTheme.titleSmall,
        ),
      ),
      if (cart.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: Text('Toque nos produtos para adicionar.'),
        ),
      for (final e in cart.entries)
        Builder(
          builder: (_) {
            final p = products.firstWhere((p) => p.product.id == e.key);
            final controls = Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE9E0EB)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Diminuir ${p.product.name}',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => increment(p, -1000),
                    icon: const Icon(Icons.remove, size: 19),
                  ),
                  InkWell(
                    onTap: () => edit(p),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 12,
                      ),
                      child: Text(
                        quantityText(e.value),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Aumentar ${p.product.name}',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => increment(p, 1000),
                    icon: const Icon(Icons.add, size: 19),
                  ),
                ],
              ),
            );
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      photo(p, size: compactItems ? 36 : 52),
                      const SizedBox(width: 10),
                      Expanded(
                        child: InkWell(
                          onTap: () => edit(p),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.product.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${money(price(p))} / ${service.unitDefinition(p.product.unit).symbol}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF33466F),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Retirar ${p.product.name}',
                        onPressed: () => increment(p, -e.value),
                        icon: const Icon(
                          Icons.delete_outline,
                          color: KadurnoTheme.debt,
                          size: 22,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      controls,
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          money(proportional(price(p), e.value, 1000)),
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: KadurnoTheme.green,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Divider(height: 1),
                ],
              ),
            );
          },
        ),
    ],
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: const AppMenu(),
    onDrawerChanged: (value) => setState(() => drawerOpen = value),
    appBar: AppBar(
      leadingWidth: 56,
      leading: const AppNavigationLeading(),
      title: Text(
        'Nova venda',
        style: TextStyle(
          fontSize: MediaQuery.sizeOf(context).width < 360 ? 18 : 22,
        ),
      ),
      actions: [
        IconButton(
          tooltip: compactItems ? 'Itens normais' : 'Reduzir tamanho dos itens',
          onPressed: () => setState(() => compactItems = !compactItems),
          icon: Icon(
            compactItems ? Icons.view_agenda_outlined : Icons.view_headline,
          ),
        ),
        IconButton(
          tooltip: 'Ver produtos seleccionados',
          onPressed: openCart,
          icon: Badge(
            label: Text('${cart.length}'),
            isLabelVisible: cart.isNotEmpty,
            child: const Icon(Icons.shopping_cart_outlined),
          ),
        ),
        IconButton(
          tooltip: 'Histórico de vendas',
          onPressed: () => context.push('/operations/sales_history'),
          icon: const Icon(Icons.history),
        ),
      ],
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFDDEEDC),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                'Total: ${money(total)}',
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: KadurnoTheme.green,
                ),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: !loaded || cart.isEmpty || checkingOut
                  ? null
                  : checkout,
              icon: const Icon(Icons.arrow_forward_rounded),
              label: const Text('Finalizar venda'),
            ),
          ],
        ),
      ),
    ),
    body: SafeArea(
      child: FutureBuilder<void>(
        future: loading,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const ContentSkeleton();
          }
          if (snapshot.hasError) {
            return Center(child: ErrorNotice(friendlyError(snapshot.error!)));
          }
          final query = search.text.toLowerCase();
          final filtered = products.where(
            (p) =>
                p.product.active &&
                (category.isEmpty || p.category == category) &&
                '${p.product.name} ${p.category} ${p.barcodes.join(' ')} ${p.product.code ?? ''}'
                    .toLowerCase()
                    .contains(query),
          );
          final catalogue = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final c in {
                      '',
                      ...products
                          .map((p) => p.category)
                          .where((c) => c.isNotEmpty),
                    })
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(c.isEmpty ? 'Todas' : c),
                          selected: category == c,
                          onSelected: (_) => setState(() => category = c),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (filtered.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'Nenhum produto encontrado. Registe produtos e entradas em Compras.',
                  ),
                ),
              for (final p in filtered)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      dense: compactItems,
                      visualDensity: compactItems
                          ? VisualDensity.compact
                          : VisualDensity.standard,
                      leading: photo(p, size: compactItems ? 36 : 48),
                      title: Text(p.product.name),
                      subtitle: Text(
                        '${money(price(p))} / ${service.unitLabels[p.product.unit] ?? p.product.unit}${compactItems ? ' · ' : '\n'}${quantityText(available(p.product.id))} disponíveis',
                      ),
                      isThreeLine: !compactItems,
                      enabled: available(p.product.id) > 0,
                      onTap: () => edit(p, adding: true),
                      trailing: const Icon(Icons.add_circle_outline),
                    ),
                  ),
                ),
            ],
          );
          return LayoutBuilder(
            builder: (context, b) {
              final compact =
                  b.maxHeight < 350 ||
                  MediaQuery.textScalerOf(context).scale(14) > 21;
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                child: Column(
                  children: [
                    SizedBox(
                      height: compact
                          ? (b.maxHeight * .3).clamp(0.0, 110.0)
                          : (b.maxHeight * .32).clamp(150.0, 240.0),
                      child: InlineScanner(
                        onCode: acceptScan,
                        paused: checkingOut || drawerOpen || cartOpen,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: search,
                      onChanged: (_) => setState(() => showCart = false),
                      decoration: const InputDecoration(
                        labelText: 'Pesquisar produto…',
                        prefixIcon: Icon(Icons.search),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: b.maxWidth >= 840
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: SingleChildScrollView(
                                    child: catalogue,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: SingleChildScrollView(
                                    child: cartPanel(),
                                  ),
                                ),
                              ],
                            )
                          : ListView(
                              children: [if (!showCart) catalogue, cartPanel()],
                            ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    ),
  );
}
