import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/core/database/database.dart';
import 'package:kadurno/core/errors/app_error.dart';
import 'package:kadurno/features/contacts/phone.dart';
import 'package:kadurno/features/foundation/foundation_service.dart';

import '../support.dart';

void main() {
  test(
    'phones normalize local and international formats and encode messages',
    () {
      expect(normalizePhone('84 123 4567'), '+258841234567');
      expect(normalizePhone('00258 (84) 123-4567'), '+258841234567');
      expect(normalizePhone('+27 82 123 4567'), '+27821234567');
      expect(normalizePhone('258841234567'), '+258841234567');
      expect(normalizePhone(''), '');
      for (final invalid in ['123', '+258abc', '84;1234567', '+000123456789']) {
        expect(() => normalizePhone(invalid), throwsA(isA<AppError>()));
      }
      const message = 'Olá, Maria. Saldo: 25,50 MT & obrigado!';
      final wa = contactUri('841234567', 'whatsapp', message: message);
      expect(wa.host, 'wa.me');
      expect(wa.path, '/258841234567');
      expect(wa.queryParameters['text'], message);
      expect(
        contactUri(
          '841234567',
          'sms',
          message: message,
        ).queryParameters['body'],
        message,
      );
      expect(contactUri('841234567', 'call').scheme, 'tel');
    },
  );
  test(
    'extended contacts persist, preserve fields on quick edits and restore',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      final s = FoundationService(
        db,
        deviceId: 'contacts',
        passwords: FastPasswords(),
      );
      addTearDown(() async {
        s.dispose();
        await db.close();
      });
      await s.initialize();
      await s.setup(setup);
      await signInAdmin(s);
      final id = await s.saveContact(
        name: 'Maria',
        phone: '841234567',
        alternatePhone: '851234567',
        address: 'Maputo',
        notes: 'Entrega à tarde',
        type: 'other',
      );
      var contact = (await s.records('contact')).single;
      expect(contact.text('phone'), '+258841234567');
      await s.saveContact(
        id: id,
        revision: contact.revision,
        name: 'Maria Silva',
        phone: contact.text('phone'),
        type: 'other',
        notes: contact.text('notes'),
      );
      contact = (await s.records('contact')).single;
      expect(contact.text('alternatePhone'), '+258851234567');
      expect(contact.text('address'), 'Maputo');
      final snapshot = await s.exportSnapshot();
      await s.restoreSnapshot(snapshot, replace: true);
      await signInAdmin(s);
      contact = (await s.records('contact')).single;
      expect(contact.id, id);
      expect(contact.text('name'), 'Maria Silva');
      expect(contact.text('address'), 'Maputo');
      await expectLater(
        s.saveContact(name: 'Inválido', phone: 'abc'),
        throwsA(isA<AppError>()),
      );
      expect(await s.records('contact'), hasLength(1));
    },
  );
}
