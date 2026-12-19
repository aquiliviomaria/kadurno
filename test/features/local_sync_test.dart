import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/core/errors/app_error.dart';
import 'package:kadurno/features/data/local_sync.dart';
import 'package:kadurno/features/data/local_transfer.dart';
import 'package:kadurno/features/data/sync_merge.dart';

void main() {
  test(
    'local encrypted bidirectional transport and explicit conflicts',
    () async {
      var approvals = 0, calls = 0;
      final host = await LocalSync.start(
        host: '127.0.0.1',
        device: 'host',
        business: 'business',
        account: 'paulo',
        name: 'Paulo',
        loopback: true,
        approve: (_) async {
          approvals++;
          return true;
        },
        exchange: (request) async {
          calls++;
          if (request['rejected'] == true) {
            throw const AppError('Sem permissão');
          }
          if (request['conflict'] == true) {
            throw const SyncConflict('Conflito preservado');
          }
          return {
            'request': request['request'],
            'received': request['change'],
            'change': 'venda da Maria',
          };
        },
      );
      addTearDown(host.close);
      final ticket = SyncTicket.decode(host.ticket.encode());
      final response = await LocalSync.exchange(ticket, {
        'request': 'one',
        'account': 'paulo',
        'device': 'peer',
        'change': 'venda do Paulo',
      });
      expect(response['received'], 'venda do Paulo');
      expect(response['change'], 'venda da Maria');
      await expectLater(
        LocalSync.exchange(ticket, {
          'request': 'two',
          'account': 'paulo',
          'device': 'peer',
          'conflict': true,
        }),
        throwsA(isA<SyncConflict>()),
      );
      await expectLater(
        LocalSync.exchange(ticket, {
          'request': 'three',
          'account': 'paulo',
          'device': 'peer',
          'rejected': true,
        }),
        throwsA(isA<SyncRejected>()),
      );
      expect(approvals, 1);
      expect(calls, 3);
    },
  );
  test('QR payload encryption rejects alteration and another key', () async {
    final key = transferSecret();
    final encrypted = await SyncCipher.encrypt({'value': 123}, key);
    expect((await SyncCipher.decrypt(encrypted, key))['value'], 123);
    await expectLater(
      SyncCipher.decrypt(encrypted, transferSecret()),
      throwsA(anything),
    );
  });
}
