import '../../app/navigation.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../app/components.dart';
import '../../app/providers.dart';
import '../../core/errors/app_error.dart';
import '../../core/money/money.dart';
import '../../core/security/backup_cipher.dart';
import '../foundation/foundation_service.dart';
import '../operations/operation_form.dart';
import '../operations/operations_screen.dart';
import 'csv_codec.dart';
import 'catalogue_import.dart';
import 'xlsx_reader.dart';
import 'file_io.dart';

class DataScreen extends ConsumerStatefulWidget {
  const DataScreen({super.key});
  @override
  ConsumerState<DataScreen> createState() => _DataScreenState();
}

class _DataScreenState extends ConsumerState<DataScreen> {
  FoundationService get service => ref.read(foundationProvider);
  bool busy = false;
  String? status;
  String reportModule = 'shop';
  Future<void> run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      status = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => status = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> backup() async {
    await operationForm(
      context,
      'Guardar cópia de segurança',
      const [
        OperationField(
          'password',
          'Senha desta cópia',
          secret: true,
          hint: '8 a 128 caracteres. Necessária para restaurar a cópia.',
        ),
        OperationField('confirm', 'Repetir senha', secret: true),
      ],
      (v) async {
        if (v['password'] != v['confirm']) {
          throw const AppError('As senhas não coincidem.');
        }
        final data = await BackupCipher.encrypt(
          await service.exportSnapshot(),
          v['password']!,
        );
        if (!await saveFile(service, 'kadurno-${today()}.kadurno', data)) {
          throw const AppError('Gravação cancelada.');
        }
        if (mounted) {
          setState(
            () => status = 'Cópia protegida por senha guardada, com todas as lojas, fotografias e registos.',
          );
        }
      },
    );
  }

  Future<void> restore() async {
    final file = await selectFile(service);
    if (file == null || !mounted) return;
    if (await file.length() > BackupCipher.maxBytes) {
      throw const AppError('O ficheiro excede 64 MB.');
    }
    final bytes = await file.readAsBytes();
    Json? snapshot;
    if (!mounted) return;
    final opened = await operationForm(
      context,
      'Abrir cópia',
      const [OperationField('password', 'Senha da cópia', secret: true)],
      (v) async {
        snapshot = await BackupCipher.decrypt(bytes, v['password']!);
      },
    );
    if (!opened || !mounted) return;
    await confirmRestore(context, service, snapshot!);
  }

  Future<void> catalogueExport() async {
    final products = await service.listProducts(includeInactive: true);
    final csv = CsvCodec.encode([
      [
        'nome',
        'categoria',
        'codigo',
        'barras',
        'unidade',
        'custo',
        'preco',
        'activo',
        'minimo',
        'margem',
      ],
      for (final p in products)
        [
          p.product.name,
          p.category,
          p.product.code,
          p.product.barcode,
          p.product.unit,
          Money(p.product.costMinor).format('').trim(),
          Money(p.product.priceMinor).format('').trim(),
          p.product.active ? '1' : '0',
          quantityText(amount(p.metadata, 'minimum')),
          Money(amount(p.metadata, 'margin')).format('').trim(),
        ],
    ]);
    await saveFile(
      service,
      'kadurno-produtos.csv',
      Uint8List.fromList(utf8.encode(csv)),
      mime: 'text/csv',
    );
  }

  Future<void> importCatalogue() async {
    final file = await selectFile(service);
    if (file == null) return;
    if (await file.length() > 16 * 1024 * 1024) {
      throw const AppError('Importe ficheiros até 16 MB.');
    }
    final csv = file.name.toLowerCase().endsWith('.xlsx')
        ? XlsxReader.decode(await file.readAsBytes())
        : CsvCodec.decode(await file.readAsString());
    final headings = csv.first,
        options = {
          '': 'Não importar',
          for (var i = 0; i < headings.length; i++) '$i': headings[i],
        };
    final mapping = <String, String>{};
    if (!mounted) return;
    final mapped = await operationForm(
      context,
      'Associar colunas',
      [
        for (final entry in {
          'nome': 'Nome do produto',
          'categoria': 'Categoria',
          'codigo': 'Código interno',
          'barras': 'Código de barras',
          'unidade': 'Unidade (unit, kg, l…)',
          'custo': 'Custo unitário',
          'preco': 'Preço de venda',
          'activo': 'Activo (1 ou 0)',
          'minimo': 'Avisar quando restarem',
          'margem': 'Margem (%)',
        }.entries)
          OperationField(
            entry.key,
            entry.value,
            initial:
                headings.indexWhere(
                      (h) => h.trim().toLowerCase() == entry.key,
                    ) <
                    0
                ? ''
                : '${headings.indexWhere((h) => h.trim().toLowerCase() == entry.key)}',
            options: options,
            optional: !['nome', 'custo', 'preco'].contains(entry.key),
          ),
      ],
      (v) async {
        mapping.addAll(v);
      },
      explanation:
          '${csv.length - 1} linhas encontradas. No Excel usamos a primeira folha e os valores guardados, sem recalcular fórmulas. Seleccione as colunas correspondentes. Datas, vendas e histórico completo via cópia Kadurno.',
    );
    if (!mapped) return;
    final existing = await service.listProducts(includeInactive: true),
        inputs = <ProductInput>[];
    final settings = await service.records('settings');
    final defaultMargin = settings.isEmpty
        ? 500
        : settings.first.number('margin');
    var updates = 0;
    for (var index = 1; index < csv.length; index++) {
      try {
        final input = importProductRow(
          csv[index],
          mapping,
          existing,
          defaultMargin: defaultMargin,
          units: service.unitLabels,
        );
        if (input.id != null) updates++;
        inputs.add(input);
      } catch (e) {
        throw AppError('Linha ${index + 1}: ${friendlyError(e)}');
      }
    }
    if (inputs.isEmpty) {
      throw const AppError('Não existem produtos para importar.');
    }
    if (!mounted) return;
    await operationForm(
      context,
      'Confirmar importação',
      const [],
      (v) async {
        await service.importProducts(inputs);
      },
      explanation:
          '${inputs.length - updates} produtos novos e $updates actualizações por código ou barras.\n\n${inputs.take(8).map((p) => '${p.name} · ${Money(p.priceMinor).format(service.business!.currency)}').join('\n')}\n\nA importação é feita por inteiro: se uma linha falhar, nenhuma alteração é guardada. Registe as quantidades em Compras.',
    );
  }

  Future<void> reportExport(bool pdf) async {
    final report = await service.report(allStores: true, module: reportModule);
    final currency = service.business!.currency;
    final rows = <List<String>>[
      ['Indicador', 'Valor'],
      for (final e in {
        'revenue': 'Receitas',
        'cogs': 'Custo do vendido',
        'expense': 'Despesas',
        'profit': 'Lucro ou prejuízo',
        'cash': 'Entradas menos saídas',
        'receive': 'Por receber',
        'pay': 'Por pagar',
        'stockValue': 'Valor dos produtos disponíveis',
      }.entries)
        [e.value, signedMoney(amount(report, e.key), currency)],
    ];
    if (pdf) {
      final doc = pw.Document();
      doc.addPage(
        pw.MultiPage(
          build: (_) => [
            pw.Header(level: 0, text: 'Kadurno - ${service.business!.name}'),
            pw.Text(
              '${reportModule == 'shop' ? 'Loja' : 'Frangos'} - Todos os estabelecimentos - ${today()}',
            ),
            pw.SizedBox(height: 16),
            pw.TableHelper.fromTextArray(data: rows),
            pw.SizedBox(height: 16),
            pw.Text(
              'Receitas menos custo do vendido e despesas. Inclui apenas as operações do módulo seleccionado. Produtos e dívidas mostram os valores de hoje.',
            ),
          ],
        ),
      );
      await saveFile(
        service,
        'kadurno-resultados.pdf',
        await doc.save(),
        mime: 'application/pdf',
      );
    } else {
      final ledger = report['ledger'] as List;
      await saveFile(
        service,
        'kadurno-movimentos.csv',
        Uint8List.fromList(
          utf8.encode(
            CsvCodec.encode([
              [
                'id',
                'estabelecimento',
                'utilizador',
                'data',
                'tipo',
                'metodo',
                'entrada_saida_centavos',
                'receita_centavos',
                'custo_centavos',
                'despesa_centavos',
              ],
              for (final raw in ledger)
                [
                  raw['id'],
                  raw['store_id'],
                  raw['user_id'],
                  DateTime.fromMillisecondsSinceEpoch(raw['created_at'] as int)
                      .toIso8601String(),
                  raw['kind'],
                  raw['method'],
                  raw['cash_minor'],
                  raw['revenue_minor'],
                  raw['cogs_minor'],
                  raw['expense_minor'],
                ],
            ]),
          ),
        ),
        mime: 'text/csv',
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: service.signedIn ? const AppMenu() : null,
    appBar: AppBar(
      leadingWidth: service.signedIn ? (56) : null,
      leading: service.signedIn ? const AppNavigationLeading() : null,
      title: const Text('Dados e cópias de segurança'),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                'O seu negócio consigo',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 12),
              const Text(
                'A cópia Kadurno inclui todos os dados e fotografias. CSV serve para trocar listas de produtos; PDF serve para consultar resultados.',
              ),
              const SizedBox(height: 24),
              if (busy) const LinearProgressIndicator(),
              if (status != null)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(status!),
                ),
              ListTile(
                leading: const Icon(Icons.qr_code),
                title: const Text('Enviar para outro telemóvel'),
                onTap: busy ? null : () => context.push('/transfer'),
              ),
              if (service.configured) ...[
                ListTile(
                  leading: const Icon(Icons.backup_outlined),
                  title: const Text('Guardar uma cópia com senha'),
                  onTap: busy ? null : () => run(backup),
                ),
                ListTile(
                  leading: const Icon(Icons.upload_file),
                  title: const Text('Guardar lista de produtos (CSV)'),
                  onTap: busy ? null : () => run(catalogueExport),
                ),
                ListTile(
                  leading: const Icon(Icons.download),
                  title: const Text('Trazer produtos de um ficheiro'),
                  onTap: busy ? null : () => run(importCatalogue),
                ),
                choiceField(
                  label: 'Módulo dos relatórios',
                  value: reportModule,
                  options: const {'shop': 'Loja', 'poultry': 'Frangos'},
                  onChanged: (v) => setState(() => reportModule = v),
                ),
                ListTile(
                  leading: const Icon(Icons.picture_as_pdf),
                  title: const Text('Guardar resultados em PDF'),
                  onTap: busy ? null : () => run(() => reportExport(true)),
                ),
                ListTile(
                  leading: const Icon(Icons.table_chart_outlined),
                  title: const Text('Guardar entradas e saídas (CSV)'),
                  onTap: busy ? null : () => run(() => reportExport(false)),
                ),
              ],
              ListTile(
                leading: const Icon(Icons.restore),
                title: const Text('Recuperar uma cópia guardada'),
                onTap: busy ? null : () => run(restore),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<void> confirmRestore(
  BuildContext context,
  FoundationService service,
  Json snapshot,
) async {
  final replacing = service.configured;
  await operationForm(
    context,
    'Restaurar ${snapshot['business']}',
    [
      const OperationField('confirmation', 'Escreva RESTAURAR para confirmar'),
      if (replacing)
        const OperationField(
          'safetyPassword',
          'Senha para guardar a cópia do negócio actual',
          secret: true,
        ),
    ],
    (v) async {
      if (v['confirmation'] != 'RESTAURAR') {
        throw const AppError('Escreva RESTAURAR para confirmar.');
      }
      if (replacing) {
        final safety = await BackupCipher.encrypt(
          await service.exportSnapshot(),
          v['safetyPassword']!,
        );
        if (!await saveFile(
          service,
          'kadurno-antes-da-reposicao-${today()}.kadurno',
          safety,
        )) {
          throw const AppError(
            'Guarde a cópia actual antes de substituir os dados.',
          );
        }
      }
      await service.restoreSnapshot(snapshot, replace: replacing);
    },
    explanation:
        'Cópia de ${snapshot['createdAt']}. ${replacing ? 'O negócio deste dispositivo será substituído. Primeiro será guardada uma cópia do estado actual.' : 'Será importado o negócio completo. Entre com um dos perfis existentes na cópia.'}',
  );
}
