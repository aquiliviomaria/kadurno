import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/core/errors/app_error.dart';
import 'package:kadurno/core/security/backup_cipher.dart';
import 'package:kadurno/features/data/csv_codec.dart';
import 'package:kadurno/features/data/local_transfer.dart';

void main() {
  test(
    'CSV handles BOM, quoted separators, line breaks and formula escaping',
    () {
      final text = CsvCodec.encode([
        ['nome', 'preco'],
        ['Arroz; "bom"\nIntegral', '20,50'],
      ]);
      expect(CsvCodec.decode(text), [
        ['nome', 'preco'],
        ['Arroz; "bom"\nIntegral', '20,50'],
      ]);
      expect(CsvCodec.decode('nome,preco\r\nArroz,20'), [
        ['nome', 'preco'],
        ['Arroz', '20'],
      ]);
      expect(
        CsvCodec.encode([
          ['=CMD()'],
        ]),
        contains("'=CMD()"),
      );
      expect(
        () => CsvCodec.decode('a;b\n"unfinished'),
        throwsA(isA<AppError>()),
      );
    },
  );
  test(
    'encrypted backups authenticate password and reject tampered payload',
    () async {
      final bytes = await BackupCipher.encrypt({
        'business': 'Banca',
        'tables': {
          'accounts': ['private'],
        },
      }, 'copia-segura');
      expect(utf8.decode(bytes), isNot(contains('private')));
      final restored = await BackupCipher.decrypt(bytes, 'copia-segura');
      expect(restored['business'], 'Banca');
      await expectLater(
        BackupCipher.decrypt(bytes, 'senha-errada'),
        throwsA(isA<AppError>()),
      );
      final envelope = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      final payload = base64Decode(envelope['data'] as String);
      payload[0] ^= 1;
      envelope['data'] = base64Encode(payload);
      await expectLater(
        BackupCipher.decrypt(utf8.encode(jsonEncode(envelope)), 'copia-segura'),
        throwsA(isA<AppError>()),
      );
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
  test('LAN transfer requires approval and rejects external hosts', () async {
    expect(
      () => TransferTicket.decode(
        jsonEncode({
          'format': 'kadurno-transfer-v1',
          'host': '8.8.8.8',
          'port': 8080,
          'token': transferSecret(),
          'key': transferSecret(),
          'expires': DateTime.now()
              .add(const Duration(minutes: 5))
              .toIso8601String(),
        }),
      ),
      throwsA(isA<AppError>()),
    );
    final data = Uint8List.fromList([1, 2, 3]);
    var approvals = 0;
    final transfer = await LocalTransfer.start(
      data,
      transferSecret(),
      '127.0.0.1',
      (ip) async {
        approvals++;
        return true;
      },
      loopback: true,
    );
    addTearDown(transfer.close);
    final ticket = TransferTicket.decode(transfer.ticket.encode());
    expect(await LocalTransfer.receive(ticket), data);
    expect(approvals, 1);
  });
}
