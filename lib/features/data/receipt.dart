import 'package:pdf/widgets.dart' as pw;

import '../../core/money/money.dart';
import '../foundation/foundation_service.dart';
import 'file_io.dart';

Future<void> exportSaleReceipt(
  FoundationService service,
  BusinessRecord sale,
) async {
  // Re-read under the active session; the screen's cached row is not authorization.
  final fresh = (await service.records('sale'))
      .firstWhere((r) => r.id == sale.id);
  final currency = service.business!.currency;
  String money(int n) => Money(n).format(currency);
  final doc = pw.Document();
  doc.addPage(
    pw.MultiPage(
      build: (_) => [
        pw.Header(level: 0, text: 'Kadurno - Comprovativo de venda'),
        pw.Text(service.business!.name),
        pw.Text('Venda: ${fresh.id}'),
        pw.Text(
          'Data: ${fresh.createdAt.toLocal().toString().substring(0, 16)}',
        ),
        pw.Text('Registada por: ${fresh.text('user')}'),
        pw.SizedBox(height: 16),
        pw.TableHelper.fromTextArray(
          headers: ['Produto', 'Quantidade', 'Total'],
          data: [
            for (final raw in fresh.data['lines'] as List)
              [
                raw['name'],
                '${quantityText(amount(raw as Json, 'quantity'))} ${service.unitLabels[raw['unit']] ?? raw['unit']}',
                money(amount(raw, 'total')),
              ],
          ],
        ),
        pw.SizedBox(height: 16),
        pw.Text('Total: ${money(fresh.number('total'))}'),
        pw.Text('Recebido na venda: ${money(fresh.number('paid'))}'),
        pw.Text('Troco: ${money(fresh.number('change'))}'),
        if (fresh.data['payments'] is List)
          for (final p in fresh.data['payments'] as List)
            pw.Text(
              '${paymentMethods[p['method']]}: ${money(amount(p as Json, 'amount'))}',
            ),
        if (fresh.data['payments'] is! List)
          pw.Text('Pagamento: ${paymentMethods[fresh.text('method')]}'),
        pw.Text(
          'Saldo inicial a pagar: ${money(fresh.number('total') - fresh.number('paid'))}',
        ),
        pw.Text('Devoluções registadas: ${money(fresh.number('returned'))}'),
        pw.SizedBox(height: 16),
        pw.Text(
          'Comprovativo interno de gestão. Pagamentos posteriores e saldo actual estão no registo de dívidas.',
        ),
      ],
    ),
  );
  await saveFile(
    service,
    'kadurno-venda-${fresh.id.substring(0, 8)}.pdf',
    await doc.save(),
    mime: 'application/pdf',
  );
}
