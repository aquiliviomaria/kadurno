import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../errors/app_error.dart';
import 'passwords.dart';

/// A portable, authenticated envelope. Never stores the password or raw key.
class BackupCipher {
  static const maxBytes = 64 * 1024 * 1024;
  static const aad = 'kadurno-backup-v1';
  static Future<Uint8List> encrypt(
    Map<String, dynamic> snapshot,
    String password,
  ) {
    Passwords().validate(password);
    return Isolate.run(() async {
      final random = Random.secure();
      final salt = List<int>.generate(16, (_) => random.nextInt(256));
      final key = await _key(password, salt);
      final plain = utf8.encode(jsonEncode(snapshot));
      if (plain.length > maxBytes * 3 ~/ 4) {
        throw const AppError('A cópia excede o limite de 48 MB.');
      }
      final box = await AesGcm.with256bits().encrypt(
        plain,
        secretKey: key,
        aad: utf8.encode(aad),
      );
      return Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'format': aad,
            'salt': base64Encode(salt),
            'nonce': base64Encode(box.nonce),
            'mac': base64Encode(box.mac.bytes),
            'data': base64Encode(box.cipherText),
          }),
        ),
      );
    });
  }

  static Future<Map<String, dynamic>> decrypt(
    List<int> bytes,
    String password,
  ) {
    if (bytes.length > maxBytes) {
      throw const AppError('Ficheiro demasiado grande.');
    }
    Passwords().validate(password);
    return Isolate.run(() async {
      try {
        final envelope = jsonDecode(utf8.decode(bytes)) as Map;
        if (envelope['format'] != aad) throw const FormatException();
        final salt = base64Decode(envelope['salt'] as String),
            nonce = base64Decode(envelope['nonce'] as String),
            mac = base64Decode(envelope['mac'] as String),
            data = base64Decode(envelope['data'] as String);
        if (salt.length != 16 || nonce.length != 12 || mac.length != 16) {
          throw const FormatException();
        }
        final plain = await AesGcm.with256bits().decrypt(
          SecretBox(data, nonce: nonce, mac: Mac(mac)),
          secretKey: await _key(password, salt),
          aad: utf8.encode(aad),
        );
        return Map<String, dynamic>.from(jsonDecode(utf8.decode(plain)) as Map);
      } catch (_) {
        throw const AppError(
          'Não foi possível abrir a cópia. Verifique a senha e a integridade do ficheiro.',
        );
      }
    });
  }

  static Future<SecretKey> _key(String password, List<int> salt) => Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: Passwords.iterations,
    bits: 256,
  ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
}
