import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/components.dart';
import '../../app/navigation.dart';
import '../../app/providers.dart';
import '../../core/money/money.dart';
import '../../core/errors/app_error.dart';
import '../foundation/foundation_service.dart';
import '../products/media_tools.dart';
import 'operation_form.dart';

class SalesScreen extends ConsumerStatefulWidget {
  const SalesScreen({super.key});
  @override
  ConsumerState<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends ConsumerState<SalesScreen> {
  FoundationService get service => ref.read(foundationProvider);
  final search = TextEditingController();
  final cart = <String, int>{};
  List<CatalogItem> products = [];
  List<Json> stock = [];
  List<BusinessRecord> contacts = [];
  late Future<void> loading;
  @override
  void initState() {
    super.initState();
    loading = load();
  }

  Future<void> load() async {
    final source = service;
    final nextProducts = await source.listProducts();
    if (!mounted) return;
    final nextStock = await source.stock();
    if (!mounted) return;
    final nextContacts = await source.records('contact');
    if (!mounted) return;
    products = nextProducts;
    stock = nextStock;
    contacts = nextContacts;
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  int get total => cart.entries.fold(
    0,
    (sum, e) =>
        sum +
        proportional(
          products.firstWhere((p) => p.product.id == e.key).product.priceMinor,
          e.value,
          1000,
        ),
  );
  String money(int v) => Money(v).format(service.business!.currency);
  Future<void> add(CatalogItem item) async {
    final p = item.product;
    final saved = await operationForm(
      context,
      p.name,
      [
        OperationField(
          'qty',
          'Quantidade (${productUnits[p.unit]})',
          initial: quantityText(cart[p.id] ?? 1000),
        ),
      ],
      (v) async {
        final qty = quantity(v['qty']!);
        final available = stock.where((r) => r['id'] == p.id).firstOrNull;
        if (qty <= 0 || qty > amount(available ?? {}, 'quantity')) {
          throw const AppError('Não há quantidade suficiente para esta venda.');
        }
        if (['unit', 'box', 'bag', 'pack', 'dozen'].contains(p.unit) &&
            qty % 1000 != 0) {
          throw const AppError('Use unidades inteiras para este produto.');
        }
        cart[p.id] = qty;
      },
    );
    if (saved && mounted) setState(() {});
  }

  Future<void> scan() async {
    try {
      final code = await scanCode(context);
      if (code == null || !mounted) return;
      final p = products
          .where((p) => p.product.barcode == code || p.product.code == code)
          .firstOrNull;
      if (p == null) {
        search.text = code;
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Produto não encontrado. Registe-o primeiro no catálogo.',
            ),
          ),
        );
      } else {
        await add(p);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  Future<void> checkout() async {
    final originalTotal = total;
    String? saleId;
    int change = 0;
    final saved = await operationForm(
      context,
      'Concluir venda · ${money(originalTotal)}',
      [
        const OperationField('discount', 'Desconto total', initial: '0'),
        OperationField(
          'paid',
          'Valor entregue pelo cliente',
          initial: Money(originalTotal).format('').trim(),
          hint:
              '0 para fiado. Em dinheiro, o troco é calculado automaticamente.',
        ),
        const OperationField(
          'method',
          'Forma de pagamento',
          initial: 'cash',
          options: paymentMethods,
        ),
        OperationField(
          'contact',
          'Cliente (obrigatório no fiado)',
          initial: '',
          optional: true,
          options: {
            '': 'Venda sem cliente identificado',
            for (final c in contacts) c.id: c.text('name'),
          },
        ),
        const OperationField(
          'due',
          'Data combinada de pagamento (opcional)',
          optional: true,
          hint: 'AAAA-MM-DD',
        ),
      ],
      (v) async {
        final paid = Money.parse(v['paid']!).minor,
            discount = Money.parse(v['discount']!).minor;
        saleId = await service.sell(
          lines: cart.entries.map((e) => SaleLine(e.key, e.value)).toList(),
          paid: paid,
          discount: discount,
          method: v['method']!,
          contact: v['contact']!,
          due: v['due']!,
        );
        change = paid > originalTotal - discount
            ? paid - (originalTotal - discount)
            : 0;
      },
      explanation: 'Confirme os produtos do carrinho. Se faltar dinheiro, o saldo fica na dívida do cliente seleccionado.',
    );
    if (saved && mounted) {
      setState(() {
        cart.clear();
        loading = load();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Venda ${saleId!.substring(0, 8)} guardada. Troco: ${money(change)}',
          ),
        ),
      );
    }
  }

  Widget cartPanel() => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'A venda de agora',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (cart.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Text('Toque num produto para adicionar.'),
            ),
          for (final e in cart.entries)
            Builder(
              builder: (_) {
                final p = products.firstWhere((p) => p.product.id == e.key);
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(p.product.name),
                  subtitle: Text(
                    '${quantityText(e.value)} × ${money(p.product.priceMinor)}',
                  ),
                  onTap: () => add(p),
                  trailing: IconButton(
                    tooltip: 'Retirar ${p.product.name}',
                    onPressed: () => setState(() => cart.remove(e.key)),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                );
              },
            ),
          const Divider(),
          Text(
            'Total: ${money(total)}',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: cart.isEmpty ? null : checkout,
            icon: const Icon(Icons.check),
            label: const Text('Receber / vender fiado'),
          ),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: const PrimaryNavigation(selected: '/sales'),
    appBar: AppBar(
      title: const Text('Registar venda'),
      actions: [
        IconButton(
          tooltip: 'Histórico de vendas',
          onPressed: () => context.push('/operations/sales_history'),
          icon: const Icon(Icons.history),
        ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder<void>(
        future: loading,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text(friendlyError(snapshot.error!)));
          }
          final query = search.text.toLowerCase();
          final filtered = products.where(
            (p) =>
                '${p.product.name} ${p.product.barcode ?? ''} ${p.product.code ?? ''}'
                    .toLowerCase()
                    .contains(query),
          );
          final catalogue = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Procurar produto ou código',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    tooltip: 'Ler código',
                    onPressed: scan,
                    icon: const Icon(Icons.qr_code_scanner),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (products.isEmpty)
                const Text(
                  'Adicione os seus produtos e registe o que comprou em Compras. Depois já pode vender.',
                ),
              for (final p in filtered)
                Builder(
                  builder: (_) {
                    final q = amount(
                      stock.where((r) => r['id'] == p.product.id).firstOrNull ??
                          {},
                      'quantity',
                    );
                    final photo = label(p.metadata, 'photo');
                    return Card(
                      child: ListTile(
                        enabled: q > 0,
                        onTap: q > 0 ? () => add(p) : null,
                        leading: photo.isEmpty
                            ? const Icon(Icons.shopping_bag_outlined)
                            : Image.memory(
                                base64Decode(photo),
                                width: 48,
                                height: 48,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    const Icon(Icons.image_not_supported),
                              ),
                        title: Text(p.product.name),
                        subtitle: Text(
                          '${money(p.product.priceMinor)} / ${productUnits[p.product.unit]} · ${quantityText(q)} disponíveis',
                        ),
                        trailing: const Icon(Icons.add_circle_outline),
                      ),
                    );
                  },
                ),
            ],
          );
          return LayoutBuilder(
            builder: (context, bounds) => SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1200),
                  child: bounds.maxWidth >= 840
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: catalogue),
                            const SizedBox(width: 24),
                            SizedBox(width: 360, child: cartPanel()),
                          ],
                        )
                      : Column(
                          children: [
                            cartPanel(),
                            const SizedBox(height: 20),
                            catalogue,
                          ],
                        ),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}
