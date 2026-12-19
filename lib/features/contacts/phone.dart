import '../../core/errors/app_error.dart';

String normalizePhone(String raw) {
  var value = raw.trim().replaceAll(RegExp(r'[\s().-]'), '');
  if (value.isEmpty) return '';
  if (value.startsWith('00')) value = '+${value.substring(2)}';
  if (RegExp(r'^\d{9}$').hasMatch(value)) value = '+258$value';
  if (RegExp(r'^258\d{9}$').hasMatch(value)) value = '+$value';
  if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(value)) {
    throw const AppError(
      'Introduza um telefone válido. Para números de Moçambique, use 9 dígitos ou +258 seguido do número.',
    );
  }
  return value;
}

Uri contactUri(String phone, String action, {String message = ''}) {
  final number = normalizePhone(phone);
  if (number.isEmpty) throw const AppError('Este contacto não tem telefone.');
  return switch (action) {
    'call' => Uri(scheme: 'tel', path: number),
    'sms' => Uri.parse(
      'sms:$number${message.isEmpty ? '' : '?body=${Uri.encodeComponent(message)}'}',
    ),
    'whatsapp' => Uri.https(
      'wa.me',
      '/${number.substring(1)}',
      message.isEmpty ? null : {'text': message},
    ),
    _ => throw const AppError('Acção de contacto inválida.'),
  };
}
