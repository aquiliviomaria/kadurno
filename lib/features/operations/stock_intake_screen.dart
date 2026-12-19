import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../app/components.dart';
import '../../app/motion.dart';
import '../../app/providers.dart';
import '../../core/errors/app_error.dart';
import '../../core/money/money.dart';
import '../foundation/foundation_service.dart';
import '../products/media_tools.dart';
import '../products/product_thumbnail.dart';
import 'stock_intake_draft.dart';
import 'stock_intake_editor.dart';

class StockIntakeScreen extends ConsumerStatefulWidget {
  const StockIntakeScreen({super.key, this.barcode = ''});
  final String barcode;
  @override
  ConsumerState<StockIntakeScreen> createState() => _StockIntakeScreenState();
}

class _StockIntakeScreenState extends ConsumerState<StockIntakeScreen> {
  late final s = ref.read(foundationProvider);
  late final store = s.selectedEstablishmentId!;
  late final scope = '${s.business!.id}/${s.currentUser!.id}/$store';
  late final drafts = ref.read(stockIntakeDraftsProvider);
  late StockIntakeDraft draft = drafts.putIfAbsent(scope, StockIntakeDraft.new);
  late Future<void> loading;
  List<CatalogItem> products = [];
  List<Json> stocks = [];
  bool busy = false, committed = false, scanning = false;
  String? error;
  @override
  void initState() {
    super.initState();
    loading = load();
  }

  Future<void> load() async {
    products = await s.listProducts(includeInactive: true);
    if (!mounted) return;
    stocks = await s.stock();
    if (mounted && widget.barcode.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        try {
          await accept(context, widget.barcode);
        } catch (e) {
          if (mounted) setState(() => error = friendlyError(e));
        }
      });
    }
  }

  void checkScope() {
    if (!s.signedIn ||
        scope !=
            '${s.business!.id}/${s.currentUser!.id}/${s.selectedEstablishmentId}') {
      throw const AppError(
        'Regresse à loja onde iniciou este registo. A lista foi conservada.',
      );
    }
  }

  Future<void> edit(IntakeDraftLine line, {BuildContext? parent}) async {
    final result = await showDialog<IntakeDraftLine>(
      context: parent ?? context,
      barrierDismissible: false,
      builder: (_) => StockIntakeEditor(service: s, line: line),
    );
    if (result == null || !mounted) return;
    checkScope();
    setState(() {
      final index = draft.lines.indexWhere((l) => l.key == line.key);
      if (index < 0) {
        draft.lines.add(result);
      } else {
        draft.lines[index] = result;
      }
    });
  }

  Future<String?> choose(
    BuildContext parent, {
    String? code,
  }) async => showDialog<String>(
    context: parent,
    builder: (dialog) {
      var query = '';
      return StatefulBuilder(
        builder: (context, update) => AlertDialog(
          icon: const DialogEmblem(
            Icons.inventory_2_rounded,
            color: Color(0xFF3478F6),
          ),
          title: Text(
            code == null ? 'Escolher produto' : 'Código ainda não registado',
          ),
          content: SizedBox(
            width: 520,
            height: 400,
            child: Column(
              children: [
                if (code != null)
                  Text(
                    'Código: $code\nCrie uma ficha ou associe a um produto existente.',
                  ),
                TextField(
                  decoration: const InputDecoration(
                    labelText: 'Procurar produto',
                  ),
                  onChanged: (v) => update(() => query = v.toLowerCase()),
                ),
                if (s.can(Capability.products))
                  TextButton.icon(
                    onPressed: () => Navigator.pop(dialog, 'new'),
                    icon: const Icon(Icons.add),
                    label: const Text('Novo produto'),
                  ),
                Expanded(
                  child: ListView(
                    children: [
                      for (final l in draft.lines.where(
                        (l) =>
                            l.item == null &&
                            l.name.toLowerCase().contains(query),
                      ))
                        ListTile(
                          title: Text(l.name),
                          subtitle: const Text('Novo nesta entrada'),
                          onTap: () => Navigator.pop(dialog, l.key),
                        ),
                      for (final p in products.where(
                        (p) =>
                            p.product.active &&
                            p.product.name.toLowerCase().contains(query),
                      ))
                        ListTile(
                          leading: ProductThumbnail(
                            name: p.product.name,
                            category: p.category,
                            photo: label(p.metadata, 'photo'),
                          ),
                          title: Text(p.product.name),
                          subtitle: Text(
                            '${s.unitLabels[p.product.unit]} · ${Money(p.product.priceMinor).format('MZN')}',
                          ),
                          onTap: () => Navigator.pop(dialog, p.product.id),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      );
    },
  );
  Future<String> accept(BuildContext parent, String code) async {
    checkScope();
    if (busy || committed) {
      throw const AppError('Termine a confirmação antes de continuar.');
    }
    if (code.isEmpty || code.length > 128) {
      throw const AppError('Código de barras inválido.');
    }
    final staged = draft.byCode(code);
    if (staged != null) {
      setState(() => staged.addScan());
      return '${staged.name}: ${quantityText(staged.quantity)} ${s.unitLabels[staged.purchaseUnit]} na lista';
    }
    final existing = products.where((p) => p.matchesBarcode(code)).firstOrNull;
    if (existing != null) {
      if (!existing.product.active) {
        throw const AppError(
          'Este produto está desactivado. Active-o em Produtos.',
        );
      }
      setState(() => draft.include(existing, code: code));
      final line = draft.byProduct(existing.product.id)!;
      return '${line.name}: ${quantityText(line.quantity)} ${s.unitLabels[line.purchaseUnit]} na lista';
    }
    if (!s.can(Capability.products)) {
      throw const AppError(
        'Código desconhecido. Peça ao responsável para registar ou associar este código.',
      );
    }
    final selected = await choose(parent, code: code);
    if (selected == null || !mounted || !parent.mounted) {
      return 'Leitura cancelada.';
    }
    checkScope();
    if (selected == 'new') {
      await edit(
        IntakeDraftLine(
          key: 'new:${const Uuid().v4()}',
          name: '',
          saleUnit: 'unit',
          purchaseUnit: 'unit',
          barcodes: {code},
        ),
        parent: parent,
      );
    } else {
      final newLine = draft.lines
          .where((l) => l.key == selected && l.item == null)
          .firstOrNull;
      setState(() {
        if (newLine != null) {
          newLine.barcodes.add(code);
          newLine.addScan();
        } else {
          draft.include(
            products.firstWhere((p) => p.product.id == selected),
            code: code,
          );
        }
      });
    }
    final line = draft.byCode(code);
    return line == null
        ? 'Leitura cancelada.'
        : '${line.name}: ${quantityText(line.quantity)} ${s.unitLabels[line.purchaseUnit]} na lista';
  }

  Future<void> scan() async {
    if (scanning) return;
    setState(() => scanning = true);
    try {
      checkScope();
      await s.externalActivity(() => scanCodes(context, accept));
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => scanning = false);
    }
  }

  Future<void> manual() async {
    final selected = await choose(context);
    if (selected == null || !mounted) return;
    try {
      checkScope();
      if (selected == 'new') {
        await edit(
          IntakeDraftLine(
            key: 'new:${const Uuid().v4()}',
            name: '',
            saleUnit: 'unit',
            purchaseUnit: 'unit',
          ),
        );
      } else {
        final staged = draft.lines.where((l) => l.key == selected).firstOrNull;
        if (staged != null) {
          await edit(staged);
        } else {
          final line = IntakeDraftLine.existing(
            products.firstWhere((p) => p.product.id == selected),
          );
          await edit(line);
        }
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    }
  }

  String stockLabel(IntakeDraftLine line) {
    if (line.item == null) return 'Novo produto';
    final row = stocks
        .where((r) => r['id'] == line.item!.product.id)
        .firstOrNull;
    return 'Stock actual: ${quantityText(amount(row ?? {}, 'quantity'))} ${s.unitLabels[line.saleUnit]}';
  }

  Future<void> confirm() async {
    if (busy || committed || draft.lines.isEmpty) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      checkScope();
      await s.confirmStockIntake(
        requestId: draft.requestId,
        establishment: store,
        lines: draft.lines.map((l) => l.input(s)).toList(),
        method: draft.method,
      );
      committed = true;
      drafts.remove(scope);
      if (mounted) {
        setState(() => busy = false);
        // Page routes must rebuild PopScope before a successful commit can pop.
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Theme.of(context).colorScheme.surface,
            content: const ActionMotion(
              kind: 'purchase',
              label: 'Entrada confirmada. Stock actualizado.',
            ),
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Registo em massa')),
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
            final quantities = <String, int>{};
            for (final l in draft.lines) {
              quantities.update(
                l.purchaseUnit,
                (q) => q + l.quantity,
                ifAbsent: () => l.quantity,
              );
            }
            return AbsorbPointer(
              absorbing: busy || committed,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'Leia os códigos, confira as quantidades e confirme a entrada. O stock só muda na confirmação.',
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: scanning ? null : scan,
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('Ler códigos de barras'),
                  ),
                  TextButton.icon(
                    onPressed: manual,
                    icon: const Icon(Icons.search),
                    label: const Text('Adicionar manualmente'),
                  ),
                  ErrorNotice(error),
                  Text(
                    '${draft.lines.length} produtos · ${quantities.entries.map((e) => '${quantityText(e.value)} ${s.unitLabels[e.key]}').join(' + ')}',
                  ),
                  for (final line in draft.lines)
                    Card(
                      child: Column(
                        children: [
                          ListTile(
                            leading: ProductThumbnail(
                              name: line.name,
                              category: line.category,
                              photo: line.photo,
                            ),
                            title: Text(line.name),
                            subtitle: Text(
                              '${quantityText(line.quantity)} ${s.unitLabels[line.purchaseUnit]} · ${stockLabel(line)}\nSubtotal: ${Money(line.goods + line.extra).format('MZN')}\nCusto por ${s.unitLabels[line.purchaseUnit]}: ${Money(proportional(line.goods + line.extra, 1000, line.quantity)).format('MZN')}',
                            ),
                            onTap: () => edit(line),
                          ),
                          Wrap(
                            children: [
                              TextButton.icon(
                                onPressed: () => edit(line),
                                icon: const Icon(Icons.edit_outlined),
                                label: const Text('Editar quantidade e custo'),
                              ),
                              IconButton(
                                tooltip: 'Remover ${line.name}',
                                onPressed: () =>
                                    setState(() => draft.lines.remove(line)),
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  choiceField(
                    label: 'Pagamento da compra',
                    value: draft.method,
                    options: const {
                      'cash': 'Dinheiro',
                      'mpesa': 'M-Pesa',
                      'emola': 'e-Mola',
                      'bank': 'Transferência',
                    },
                    onChanged: (v) => setState(() => draft.method = v),
                  ),
                  const Text(
                    'O custo total será registado como pago pelo meio seleccionado.',
                  ),
                  Text(
                    'Total da compra: ${Money(draft.total).format('MZN')}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: draft.lines.isEmpty ? null : confirm,
                    icon: const Icon(Icons.check),
                    label: Text(busy ? 'A confirmar…' : 'Confirmar entrada'),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
}
