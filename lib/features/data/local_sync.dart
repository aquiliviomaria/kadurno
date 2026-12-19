import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:isolate';

import 'package:cryptography/cryptography.dart';

import '../../core/errors/app_error.dart';
import '../../core/security/backup_cipher.dart';
import 'local_transfer.dart';
import 'sync_merge.dart';

/// The host explicitly rejected the request before committing it.
class SyncRejected extends AppError {
  const SyncRejected(super.message);
}

// QR carries a fresh random 256-bit key, so password stretching is unnecessary.
class SyncCipher {
  static Future<Uint8List> encrypt(SyncJson data, String key) =>
      Isolate.run(() async {
        final plain = utf8.encode(jsonEncode(data));
        if (plain.length > BackupCipher.maxBytes * 3 ~/ 4) {
          throw const AppError('Dados demasiado grandes.');
        }
        final box = await AesGcm.with256bits().encrypt(
          plain,
          secretKey: SecretKey(base64Url.decode(key)),
          aad: utf8.encode('kadurno-sync-v1'),
        );
        return Uint8List.fromList(
          utf8.encode(
            jsonEncode({
              'nonce': base64Encode(box.nonce),
              'mac': base64Encode(box.mac.bytes),
              'data': base64Encode(box.cipherText),
            }),
          ),
        );
      });
  static Future<SyncJson> decrypt(List<int> bytes, String key) =>
      Isolate.run(() async {
        if (bytes.length > BackupCipher.maxBytes) {
          throw const AppError('Dados demasiado grandes.');
        }
        final envelope = jsonDecode(utf8.decode(bytes)) as Map;
        final box = SecretBox(
          base64Decode(envelope['data'] as String),
          nonce: base64Decode(envelope['nonce'] as String),
          mac: Mac(base64Decode(envelope['mac'] as String)),
        );
        final plain = await AesGcm.with256bits().decrypt(
          box,
          secretKey: SecretKey(base64Url.decode(key)),
          aad: utf8.encode('kadurno-sync-v1'),
        );
        return Map<String, dynamic>.from(jsonDecode(utf8.decode(plain)) as Map);
      });
}

class SyncTicket {
  const SyncTicket(
    this.transport,
    this.hostDevice,
    this.business,
    this.account,
    this.name,
  );
  final TransferTicket transport;
  final String hostDevice, business, account, name;
  String encode() => jsonEncode({
    'format': 'kadurno-sync-v1',
    'transport': jsonDecode(transport.encode()),
    'hostDevice': hostDevice,
    'business': business,
    'account': account,
    'name': name,
  });
  factory SyncTicket.decode(String source) {
    try {
      if (source.length > 4096) throw const FormatException();
      final map = jsonDecode(source) as Map;
      if (map['format'] != 'kadurno-sync-v1') throw const FormatException();
      return SyncTicket(
        TransferTicket.decode(jsonEncode(map['transport'])),
        map['hostDevice'] as String,
        map['business'] as String,
        map['account'] as String,
        map['name'] as String,
      );
    } catch (_) {
      throw const AppError('QR de sincronização inválido ou expirado.');
    }
  }
}

Future<Uint8List> _readBody(Stream<List<int>> stream) async {
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in stream.timeout(const Duration(seconds: 30))) {
    if (bytes.length + chunk.length > BackupCipher.maxBytes) {
      throw const AppError('Dados demasiado grandes para sincronizar.');
    }
    bytes.add(chunk);
  }
  return bytes.takeBytes();
}

class LocalSync {
  LocalSync._(this.server, this.ticket, this.timer);
  final HttpServer server;
  final SyncTicket ticket;
  final Timer timer;
  Future<void> close() async {
    timer.cancel();
    await server.close(force: true);
  }

  static Future<LocalSync> start({
    required String host,
    required String device,
    required String business,
    required String account,
    required String name,
    required Future<bool> Function(String) approve,
    required Future<SyncJson> Function(SyncJson) exchange,
    bool loopback = false,
  }) async {
    if (!privateAddress(host)) {
      throw const AppError('Ligue os dois dispositivos à mesma rede.');
    }
    final server = await HttpServer.bind(
      loopback ? InternetAddress.loopbackIPv4 : InternetAddress.anyIPv4,
      0,
    );
    final transfer = TransferTicket(
      host,
      server.port,
      transferSecret(),
      transferSecret(),
      DateTime.now().add(const Duration(minutes: 5)),
    );
    final ticket = SyncTicket(transfer, device, business, account, name);
    final timer = Timer(
      const Duration(minutes: 5),
      () => server.close(force: true),
    );
    bool busy = false;
    String? pairedDevice;
    server.listen((request) async {
      if (busy ||
          transfer.expires.isBefore(DateTime.now()) ||
          request.method != 'POST' ||
          request.uri.path != '/sync' ||
          request.headers.value(HttpHeaders.authorizationHeader) !=
              'Bearer ${transfer.token}') {
        request.response.statusCode = HttpStatus.forbidden;
        await request.response.close();
        return;
      }
      busy = true;
      try {
        final input = await SyncCipher.decrypt(
          await _readBody(request),
          transfer.key,
        );
        if (input['account'] != account || input['device'] is! String) {
          throw const AppError('Perfil inválido.');
        }
        if (pairedDevice == null) {
          if (!await approve(
            request.connectionInfo?.remoteAddress.address ?? '',
          ).timeout(const Duration(seconds: 45), onTimeout: () => false)) {
            throw const AppError('Sincronização recusada pelo administrador.');
          }
          pairedDevice = input['device'] as String;
        }
        if (pairedDevice != input['device']) {
          throw const AppError(
            'Este QR já está associado a outro dispositivo.',
          );
        }
        SyncJson output;
        try {
          output = await exchange(input);
        } on AppError catch (e) {
          output = {'error': e.message, 'conflict': e is SyncConflict};
        }
        final bytes = await SyncCipher.encrypt(output, transfer.key);
        request.response.headers.contentType = ContentType.binary;
        request.response.headers.set('Cache-Control', 'no-store');
        request.response.add(bytes);
        await request.response.close();
      } catch (_) {
        try {
          request.response.statusCode = HttpStatus.badRequest;
          await request.response.close();
        } catch (_) {}
      } finally {
        busy = false;
      }
    });
    return LocalSync._(server, ticket, timer);
  }

  static Future<SyncJson> exchange(SyncTicket ticket, SyncJson input) async {
    if (ticket.transport.expires.isBefore(DateTime.now())) {
      throw const AppError('O QR expirou. Peça um novo ao administrador.');
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final payload = await SyncCipher.encrypt(input, ticket.transport.key);
      final request = await client.postUrl(
        Uri(
          scheme: 'http',
          host: ticket.transport.host,
          port: ticket.transport.port,
          path: '/sync',
        ),
      );
      request.followRedirects = false;
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer ${ticket.transport.token}',
      );
      request.headers.contentType = ContentType.binary;
      request.contentLength = payload.length;
      request.add(payload);
      final response = await request.close().timeout(
        const Duration(seconds: 60),
      );
      if (response.statusCode != HttpStatus.ok) {
        throw const AppError(
          'Não foi possível sincronizar. Confirme a mesma rede e gere um novo QR.',
        );
      }
      final result = await SyncCipher.decrypt(
        await _readBody(response),
        ticket.transport.key,
      );
      if (result['error'] is String) {
        if (result['conflict'] == true) {
          throw SyncConflict(result['error'] as String);
        }
        throw SyncRejected(result['error'] as String);
      }
      return result;
    } on AppError {
      rethrow;
    } catch (_) {
      throw const AppError(
        'Ligação interrompida. As alterações ficaram guardadas para a próxima tentativa.',
      );
    } finally {
      client.close(force: true);
    }
  }
}
