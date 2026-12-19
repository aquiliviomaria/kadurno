import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/components.dart';
import '../../app/illustrations.dart';
import '../../app/providers.dart';
import '../../app/navigation.dart';
import '../../core/money/money.dart';
import '../foundation/foundation_service.dart';
import '../products/product_thumbnail.dart';
import 'operation_form.dart';
import 'checkout_sheet.dart';
import '../../app/motion.dart';
import '../modules/flock_statistics.dart';
import 'operations_screen.dart' show flockKinds, signedMoney, today;

class FlockDetailScreen extends ConsumerStatefulWidget {
  const FlockDetailScreen({super.key, required this.flockId});
  final String flockId;
  @override
  ConsumerState<FlockDetailScreen> createState() => _FlockDetailScreenState();
}

class _FlockDetailScreenState extends ConsumerState<FlockDetailScreen> {
  FoundationService get service => ref.read(foundationProvider);
  late Future<void> loading;
  BusinessRecord? flock;
  List<BusinessRecord> events = [], resources = [], contacts = [], photos = [];
  bool busy = false;
  String filter = 'all';
  @override
  void initState() {
    super.initState();
    loading = load();
  }

  Future<void> load() async {
    flock = (await service.records('flock'))
        .where((r) => r.id == widget.flockId)
        .firstOrNull;
    events =
        (await service.records('flock_event'))
            .where((r) => r.text('flock') == widget.flockId)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    resources = await service.resources();
    contacts = await service.records('contact');
    photos = (await service.records('flock_photo'))
        .where((p) => p.text('flock') == widget.flockId)
        .toList();
  }

  Future<void> refresh() async {
    await load();
    if (mounted) setState(() {});
  }

  String money(int value) => signedMoney(value, service.business!.currency);
  String date(String value) {
    final d = DateTime.tryParse(value);
    return d == null
        ? value
        : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  Future<bool> record(String kind) async {
    final r = flock!;
    if (kind == 'sale') {
      int count = 0, total = 0;
      final ready = await operationForm(
        context,
        'Vender frangos · ${r.text('name')}',
        [
          const OperationField('count', 'Número de aves'),
          const OperationField('value', 'Valor total'),
        ],
        (v) async {
          count = int.parse(v['count']!);
          total = Money.parse(v['value']!).minor;
          if (count <= 0 || count > r.number('alive') || total <= 0) {
            throw const FormatException('Quantidade ou valor inválido');
          }
        },
      );
      if (!ready || !mounted) return false;
      return await showDialog<String>(
            context: context,
            barrierDismissible: false,
            builder: (_) => CheckoutSheet(
              service: service,
              total: total,
              lines: const [],
              storeId: r.storeId!,
              flockId: r.id,
              flockRevision: r.revision,
              birdCount: count,
            ),
          ) !=
          null;
    }
    return operationForm(
      context,
      '${flockKinds[kind]} · ${r.text('name')}',
      [
        if (['in', 'death', 'sale', 'other_out', 'count'].contains(kind))
          OperationField(
            'count',
            'Número de aves',
            initial: kind == 'count' ? '${r.number('alive')}' : '',
          ),
        if (['in', 'sale', 'cost'].contains(kind))
          const OperationField('value', 'Valor total'),
        if (kind == 'sale') ...[
          const OperationField('paid', 'Valor recebido agora'),
          OperationField(
            'contact',
            'Cliente (obrigatório se ficar dívida)',
            optional: true,
            options: {
              '': 'Sem cliente associado',
              for (final c in contacts) c.id: c.text('name'),
            },
          ),
          const OperationField(
            'due',
            'Data prevista de pagamento (opcional)',
            optional: true,
          ),
        ],
        if (['in', 'sale', 'cost'].contains(kind))
          const OperationField(
            'method',
            'Forma de pagamento',
            initial: 'cash',
            options: paymentMethods,
          ),
        if (kind == 'feed' || kind == 'treatment') ...[
          OperationField(
            'resource',
            kind == 'feed' ? 'Ração' : 'Medicamento',
            options: {
              '': 'Seleccione',
              for (final resource in resources.where(
                (r) => r.text('type') == kind,
              ))
                resource.id:
                    '${resource.text('name')} · ${service.unitDefinition(resource.text('unit')).symbol}',
            },
          ),
          const OperationField(
            'qty',
            'Quantidade usada',
            hint: 'Na unidade indicada no recurso seleccionado',
          ),
        ],
        if (kind == 'weight')
          const OperationField('qty', 'Peso médio por ave (kg)'),
        OperationField('date', 'Data do acontecimento', initial: today()),
        OperationField(
          'note',
          ['in', 'other_out'].contains(kind)
              ? 'Motivo'
              : 'Observações (opcional)',
          optional: !['in', 'other_out'].contains(kind),
        ),
      ],
      (values) => service.flockEvent(
        r.id,
        kind: kind,
        expectedRevision: r.revision,
        count: int.parse(values['count'] ?? '0'),
        value: values.containsKey('value')
            ? Money.parse(values['value']!).minor
            : 0,
        paid: values.containsKey('paid')
            ? Money.parse(values['paid']!).minor
            : 0,
        qty: values.containsKey('qty') ? quantity(values['qty']!) : 0,
        resource: values['resource'] ?? '',
        note: values['note']!,
        date: values['date']!,
        contact: values['contact'] ?? '',
        due: values['due'] ?? '',
        method: values['method'] ?? 'cash',
      ),
      explanation: switch (kind) {
        'count' => 'Confirme a contagem física para preparar a venda. Registe primeiro qualquer morte ou saída em falta.',
        'feed' || 'treatment' => 'A quantidade será descontada do stock avícola e o custo será associado a este lote.',
        'close' => 'O lote só pode ser fechado quando todas as aves tiverem um destino registado.',
        _ => null,
      },
    );
  }

  Future<void> action(String kind) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await refresh();
      if (!mounted || flock == null) return;
      if ((kind == 'feed' || kind == 'treatment') &&
          !resources.any((r) => r.text('type') == kind)) {
        final open = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            icon: const DialogEmblem(
              Icons.egg_rounded,
              color: Color(0xFFF59A16),
            ),
            title: Text(
              kind == 'feed' ? 'Adicionar ração' : 'Adicionar medicamento',
            ),
            content: const Text(
              'Registe o recurso e a quantidade em stock antes de dar ao lote.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Adicionar recurso'),
              ),
            ],
          ),
        );
        if (open == true && mounted) {
          await context.push('/operations/resources?type=$kind');
          await refresh();
        }
        return;
      }
      if (kind == 'sale' && flock!.data['checked'] != true) {
        if (!await record('count')) return;
        await refresh();
        if (!mounted) return;
      }
      if (await record(kind)) {
        await refresh();
        if (mounted) {
          await showActionMotion(
            context,
            kind,
            kind == 'death'
                ? 'Mortalidade registada. Lote actualizado.'
                : 'Registo guardado no lote.',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> undoEvent(BusinessRecord event) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final done = await operationForm(
        context,
        'Corrigir registo',
        [const OperationField('reason', 'O que estava errado?')],
        (v) => service.deleteRecord(event.id, event.revision, v['reason']!),
        popup: true,
        saveLabel: 'Anular registo',
        explanation: 'As aves e os valores serão repostos. Depois registe o acontecimento correcto.',
      );
      if (done && mounted) {
        await refresh();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Registo anulado. Pode registar o acontecimento correcto.',
              ),
            ),
          );
        }
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget actionTile(
    String kind,
    String title,
    IconData icon,
    Color color,
    double width,
  ) => SizedBox(
    width: width,
    child: Card(
      color: color.withValues(alpha: .09),
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: busy ? null : () => action(kind),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          child: Column(
            children: [
              MotionIllustration(
                child: ColourIcon(icon, color: color, size: 28),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: const AppMenu(),
    bottomNavigationBar: const PrimaryNavigation(
      selected: '/operations/poultry',
    ),
    appBar: AppBar(
      title: Text(flock?.text('name') ?? 'Detalhe do lote'),
      actions: [
        IconButton(
          tooltip: 'Editar ou apagar lote',
          onPressed: () async {
            await context.push('/records?record=${widget.flockId}');
            if (mounted) await refresh();
          },
          icon: const Icon(Icons.more_vert),
        ),
        IconButton(
          tooltip: 'Actualizar lote',
          onPressed: busy ? null : () => setState(() => loading = load()),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder<void>(
      future: loading,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const ContentSkeleton();
        }
        if (snapshot.hasError) {
          return Center(child: Text(friendlyError(snapshot.error!)));
        }
        final r = flock;
        if (r == null) {
          return const Center(
            child: Text('Lote não encontrado neste estabelecimento.'),
          );
        }
        final closed = r.isClosedFlock;
        final visible = events.where(
          (e) => filter == 'all' || e.text('kind') == filter,
        );
        return RefreshIndicator(
          onRefresh: refresh,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF238D60), Color(0xFF183B35)],
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    if (r.text('photo').isEmpty)
                      const IllustratedIcon('chicken', size: 82)
                    else
                      ProductThumbnail(photo: r.text('photo'), size: 82),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.text('name'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 23,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            closed
                                ? 'Lote fechado'
                                : r.data['checked'] == true
                                ? 'Contagem confirmada · pronto para vender'
                                : 'Em criação',
                            style: const TextStyle(color: Colors.white),
                          ),
                          Text(
                            'Desde ${date(r.text('start'))}${r.text('breed').isEmpty ? '' : ' · ${r.text('breed')}'}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FlockBalance(flock: r),
              const SizedBox(height: 12),
              ProfitInsight(
                result:
                    r.number('revenue') - r.number('cost') + r.number('value'),
                currency: service.business!.currency,
                provisional: !closed,
              ),
              const SizedBox(height: 20),
              if (!closed) ...[
                const Text(
                  'O que pretende registar?',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final width = (constraints.maxWidth - 12) / 2;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        actionTile(
                          'death',
                          'Registar mortes',
                          Icons.heart_broken,
                          Colors.red,
                          width,
                        ),
                        actionTile(
                          'sale',
                          'Vender frangos',
                          Icons.sell,
                          const Color(0xFF168A57),
                          width,
                        ),
                        actionTile(
                          'feed',
                          'Dar alimentação',
                          Icons.grass,
                          Colors.orange,
                          width,
                        ),
                        actionTile(
                          'treatment',
                          'Medicar / vacinar',
                          Icons.medication,
                          const Color(0xFF8043EA),
                          width,
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton.icon(
                      onPressed: busy ? null : () => action('count'),
                      icon: const Icon(Icons.fact_check_outlined),
                      label: const Text('Preparar venda'),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'Mais acções do lote',
                      onSelected: busy ? null : action,
                      itemBuilder: (_) => [
                        for (final kind in [
                          'weight',
                          'cost',
                          'in',
                          'other_out',
                          if (service.isAdmin) 'close',
                        ])
                          PopupMenuItem(
                            value: kind,
                            child: Text(flockKinds[kind]!),
                          ),
                      ],
                      child: const Padding(
                        padding: EdgeInsets.all(12),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('Mais acções'),
                            SizedBox(width: 4),
                            Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              FlockStatistics(
                flock: r,
                events: events,
                currency: service.business!.currency,
                showBalance: false,
                showInsight: false,
              ),
              if (photos.isNotEmpty)
                Card(
                  child: ExpansionTile(
                    title: Text('Fotografias (${photos.length})'),
                    leading: const Icon(Icons.photo_library_outlined),
                    children: [
                      for (final photo in photos)
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            children: [
                              ProductThumbnail(
                                photo: photo.text('photo'),
                                name: r.text('name'),
                                size: 200,
                              ),
                              Text(
                                '${date(photo.text('date'))} · ${photo.text('note')}',
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 20),
              const Text(
                'Histórico do lote',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final entry in const {
                      'all': 'Tudo',
                      'death': 'Mortes',
                      'sale': 'Vendas',
                      'feed': 'Alimentação',
                      'treatment': 'Medicação',
                    }.entries)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(entry.value),
                          selected: filter == entry.key,
                          onSelected: (_) => setState(() => filter = entry.key),
                        ),
                      ),
                  ],
                ),
              ),
              if (visible.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Ainda não existem registos nesta categoria.',
                    textAlign: TextAlign.center,
                  ),
                ),
              for (final event in visible)
                Card(
                  child: ListTile(
                    leading: MotionIllustration(
                      child: Icon(
                        event.text('kind') == 'death'
                            ? Icons.heart_broken_rounded
                            : event.text('kind') == 'sale'
                            ? Icons.shopping_cart_rounded
                            : Icons.egg_outlined,
                        color: event.text('kind') == 'death'
                            ? Colors.red
                            : const Color(0xFF168A57),
                      ),
                    ),
                    trailing: service.isAdmin
                        ? IconButton(
                            tooltip: 'Corrigir registo',
                            onPressed: busy ? null : () => undoEvent(event),
                            icon: const Icon(Icons.undo),
                          )
                        : null,
                    title: Text(
                      flockKinds[event.text('kind')] ?? event.text('kind'),
                    ),
                    subtitle: Text(
                      [
                        '${date(event.text('date'))} · ${event.text('user')}',
                        if (event.number('count') > 0)
                          '${event.number('count')} aves',
                        if (['feed', 'treatment'].contains(event.text('kind')))
                          '${resources.where((v) => v.id == event.text('resource')).firstOrNull?.text('name') ?? 'Recurso'} · ${quantityText(event.number('quantity'))} ${resources.where((v) => v.id == event.text('resource')).firstOrNull?.text('unit') ?? ''}',
                        if (event.text('kind') == 'weight')
                          '${quantityText(event.number('quantity'))} kg / ave',
                        if (event.text('kind') == 'sale')
                          'Venda: ${money(event.number('value'))} · Recebido: ${money(event.number('paid'))}',
                        if (['feed', 'treatment'].contains(event.text('kind')))
                          'Custo: ${money(event.number('cost'))}',
                        if (['cost', 'in'].contains(event.text('kind')))
                          'Valor: ${money(event.number('value'))}',
                        if (event.text('note').isNotEmpty) event.text('note'),
                      ].join('\n'),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}
