import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/core/security/passwords.dart';
import 'package:kadurno/core/errors/app_error.dart';

void main() {
  test(
    'real PBKDF2 uses unique salts and verifies without exposing passwords',
    () async {
      final passwords = Passwords();
      final first = await passwords.hash('senha-comprida123');
      final second = await passwords.hash('senha-comprida123');
      expect(first, startsWith(r'pbkdf2-sha256$600000$'));
      expect(first, isNot(second));
      expect(first, isNot(contains('senha-comprida123')));
      expect(await passwords.verify('senha-comprida123', first), isTrue);
      expect(await passwords.verify('senha-errada123', first), isFalse);
      expect(await passwords.verify('senha-comprida123', 'invalid'), isFalse);
      expect(() => passwords.validate('1234'), throwsA(isA<AppError>()));
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
