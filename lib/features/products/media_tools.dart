import 'dart:convert';

import 'package:flutter/material.dart';

import 'inline_scanner.dart';

import 'package:image_picker/image_picker.dart';

import '../../core/errors/app_error.dart';

Future<String?> pickProductPhoto({bool camera = false}) async {
  final image = await ImagePicker().pickImage(
    source: camera ? ImageSource.camera : ImageSource.gallery,
    maxWidth: 1000,
    maxHeight: 1000,
    imageQuality: 80,
  );
  if (image == null) return null;
  final bytes = await image.readAsBytes();
  if (bytes.length > 3000000) {
    throw const AppError('Escolha uma fotografia com menos de 3 MB.');
  }
  return base64Encode(bytes);
}

Future<String?> scanCode(BuildContext context) =>
    Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) =>
            BarcodeSession(single: true, onCode: (_, code) async => code),
      ),
    );

Future<void> scanCodes(
  BuildContext context,
  Future<String> Function(BuildContext, String) onCode,
) => Navigator.of(
  context,
).push<void>(MaterialPageRoute(builder: (_) => BarcodeSession(onCode: onCode)));

class BarcodeSession extends StatelessWidget {
  const BarcodeSession({super.key, required this.onCode, this.single = false});
  final Future<String> Function(BuildContext, String) onCode;
  final bool single;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(single ? 'Ler código com a câmara' : 'Leitura de produtos'),
    ),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Expanded(
              child: InlineScanner(
                onCode: (code) async {
                  if (single) {
                    Navigator.pop(context, code);
                    return 'Código lido.';
                  }
                  return onCode(context, code);
                },
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Aponte a câmara para o código de barras ou QR.',
              textAlign: TextAlign.center,
            ),
            if (!single)
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Rever produtos'),
              ),
          ],
        ),
      ),
    ),
  );
}
