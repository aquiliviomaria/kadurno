import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../../core/errors/app_error.dart';
import '../../core/security/backup_cipher.dart';

String transferSecret() => base64UrlEncode(
  List<int>.generate(32, (_) => Random.secure().nextInt(256)),
);
bool privateAddress(String host) {
  final ip = InternetAddress.tryParse(host);
  if (ip == null || ip.type != InternetAddressType.IPv4) return false;
  final b = ip.rawAddress;
  return b[0] == 10 ||
      b[0] == 127 ||
      (b[0] == 192 && b[1] == 168) ||
      (b[0] == 172 && b[1] >= 16 && b[1] <= 31);
}

class TransferTicket {
  const TransferTicket(
    this.host,
    this.port,
    this.token,
    this.key,
    this.expires,
  );
  final String host, token, key;
  final int port;
  final DateTime expires;
  String encode() => jsonEncode({
    'format': 'kadurno-transfer-v1',
    'host': host,
    'port': port,
    'token': token,
    'key': key,
    'expires': expires.toUtc().toIso8601String(),
  });
  factory TransferTicket.decode(String source) {
    try {
      if (source.length > 2048) throw const FormatException();
      final j = jsonDecode(source) as Map;
      final host = j['host'] as String,
          port = j['port'] as int,
          token = j['token'] as String,
          key = j['key'] as String,
          expires = DateTime.parse(j['expires'] as String);
      if (j['format'] != 'kadurno-transfer-v1' ||
          !privateAddress(host) ||
          port < 1024 ||
          port > 65535 ||
          !RegExp(r'^[A-Za-z0-9_=-]{40,64}$').hasMatch(token) ||
          !RegExp(r'^[A-Za-z0-9_=-]{40,64}$').hasMatch(key) ||
          expires.isBefore(DateTime.now()) ||
          expires.isAfter(DateTime.now().add(const Duration(minutes: 6)))) {
        throw const FormatException();
      }
      return TransferTicket(host, port, token, key, expires);
    } catch (_) {
      throw const AppError('Código de transferência inválido ou expirado.');
    }
  }
}

class LocalTransfer {
  LocalTransfer._(this._server, this.ticket, this._expiry);
  final HttpServer _server;
  final TransferTicket ticket;
  final Timer _expiry;
  Future<void> close() async {
    _expiry.cancel();
    await _server.close(force: true);
  }

  static Future<List<String>> addresses() async => [
    for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4))
      for (final a in i.addresses)
        if (privateAddress(a.address) && !a.isLoopback) a.address,
  ];
  static Future<LocalTransfer> start(
    Uint8List encrypted,
    String key,
    String host,
    Future<bool> Function(String) approve, {
    bool loopback = false,
  }) async {
    if (!privateAddress(host) || encrypted.length > BackupCipher.maxBytes) {
      throw const AppError('Endereço ou tamanho inválido.');
    }
    final server = await HttpServer.bind(
      loopback ? InternetAddress.loopbackIPv4 : InternetAddress.anyIPv4,
      0,
    );
    final ticket = TransferTicket(
      host,
      server.port,
      transferSecret(),
      key,
      DateTime.now().add(const Duration(minutes: 5)),
    );
    final expiry = Timer(
      const Duration(minutes: 5),
      () => server.close(force: true),
    );
    var pending = false, used = false;
    server.listen((request) async {
      try {
        if (used ||
            pending ||
            ticket.expires.isBefore(DateTime.now()) ||
            request.method != 'GET' ||
            request.uri.path != '/snapshot' ||
            request.headers.value(HttpHeaders.authorizationHeader) !=
                'Bearer ${ticket.token}') {
          request.response.statusCode = HttpStatus.forbidden;
          await request.response.close();
          return;
        }
        pending = true;
        final allowed = await approve(
          request.connectionInfo?.remoteAddress.address ?? 'desconhecido',
        ).timeout(const Duration(seconds: 45), onTimeout: () => false);
        if (!allowed) {
          pending = false;
          request.response.statusCode = HttpStatus.forbidden;
          await request.response.close();
          return;
        }
        used = true;
        request.response.headers.contentType = ContentType.binary;
        request.response.headers.set('Cache-Control', 'no-store');
        request.response.contentLength = encrypted.length;
        request.response.add(encrypted);
        await request.response.close();
        expiry.cancel();
        await server.close();
      } catch (_) {
        pending = false;
        try {
          await request.response.close();
        } catch (_) {}
      }
    });
    return LocalTransfer._(server, ticket, expiry);
  }

  static Future<Uint8List> receive(TransferTicket ticket) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(
        Uri(
          scheme: 'http',
          host: ticket.host,
          port: ticket.port,
          path: '/snapshot',
        ),
      );
      request.followRedirects = false;
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer ${ticket.token}',
      );
      final response = await request.close().timeout(
        const Duration(seconds: 55),
      );
      if (response.statusCode != HttpStatus.ok) {
        throw const AppError(
          'Transferência recusada, ocupada ou expirada. Gere um novo código.',
        );
      }
      if (response.contentLength > BackupCipher.maxBytes) {
        throw const AppError('Cópia demasiado grande.');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 20))) {
        if (bytes.length + chunk.length > BackupCipher.maxBytes) {
          throw const AppError('Cópia demasiado grande.');
        }
        bytes.add(chunk);
      }
      return bytes.takeBytes();
    } on AppError {
      rethrow;
    } catch (_) {
      throw const AppError(
        'Não foi possível ligar. Ligue ambos os dispositivos à mesma rede Wi-Fi ou hotspot e verifique o firewall.',
      );
    } finally {
      client.close(force: true);
    }
  }
}
