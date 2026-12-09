import 'package:kadurno/core/security/passwords.dart';
import 'package:kadurno/features/foundation/foundation_service.dart';

class FastPasswords extends Passwords {
  @override
  Future<String> hash(String password) async {
    validate(password);
    return 'test-hash:${password.split('').reversed.join()}';
  }

  @override
  Future<bool> verify(String password, String encoded) async =>
      encoded == await hash(password);
}

const setup = SetupInput(
  business: 'Mercearia da família',
  establishment: 'Loja principal',
  name: 'Aquilívio',
  username: 'AQUILIVIO',
  password: 'segredo-123',
);
Future<void> signInAdmin(FoundationService service) => service.login(
  service.loginUsers.firstWhere((u) => u.role == 'ADMIN').id,
  setup.password,
);
