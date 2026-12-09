import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import '../errors/app_error.dart';

/// Versioned PBKDF2-HMAC-SHA256; expensive work runs outside the UI isolate.
class Passwords {
  static const iterations = 600000;

  void validate(String password) {
    if (password.length < 8 ||
        password.length > 128 ||
        password.trim().isEmpty) {
      throw const AppError('A senha deve ter entre 8 e 128 caracteres.');
    }
  }

  Future<String> hash(String password) async {
    validate(password);
    return Isolate.run(() async {
      final random = Random.secure();
      final salt = List.generate(16, (_) => random.nextInt(256));
      final bytes = await _derive(password, salt, iterations);
      return 'pbkdf2-sha256\$$iterations\$${base64Encode(salt)}\$${base64Encode(bytes)}';
    });
  }

  Future<bool> verify(String password, String encoded) => Isolate.run(() async {
    if (password.length > 128) return false;
    final parts = encoded.split(r'$');
    if (parts.length != 4 || parts[0] != 'pbkdf2-sha256') return false;
    final rounds = int.tryParse(parts[1]);
    if (rounds == null || rounds < 100000 || rounds > 2000000) return false;
    try {
      final salt = base64Decode(parts[2]);
      final expected = base64Decode(parts[3]);
      if (salt.length != 16 || expected.length != 32) return false;
      final actual = await _derive(password, salt, rounds);
      var difference = 0;
      for (var i = 0; i < actual.length; i++) {
        difference |= actual[i] ^ expected[i];
      }
      return difference == 0;
    } on FormatException {
      return false;
    }
  });

  static Future<List<int>> _derive(
    String password,
    List<int> salt,
    int rounds,
  ) async {
    final key = await Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: rounds,
      bits: 256,
    ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
    return key.extractBytes();
  }
}
