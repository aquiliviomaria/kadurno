import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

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

Future<String?> scanCode(BuildContext context) async {
  if (!Platform.isAndroid && !Platform.isIOS && !Platform.isMacOS) {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Código do produto ou transferência'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Leia com um leitor USB ou introduza o código',
          ),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Usar código'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }
  if (!context.mounted) return null;
  return Navigator.of(context)
      .push<String>(MaterialPageRoute(builder: (_) => const _Scanner()));
}

class _Scanner extends StatefulWidget {
  const _Scanner();
  @override
  State<_Scanner> createState() => _ScannerState();
}

class _ScannerState extends State<_Scanner> {
  final controller = MobileScannerController();
  bool done = false;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Ler código'),
      actions: [
        IconButton(
          onPressed: controller.toggleTorch,
          icon: const Icon(Icons.flashlight_on_outlined),
        ),
      ],
    ),
    body: MobileScanner(
      controller: controller,
      onDetect: (capture) {
        final code = capture.barcodes.firstOrNull?.rawValue;
        if (!done && code != null && code.isNotEmpty) {
          done = true;
          Navigator.pop(context, code);
        }
      },
    ),
  );
}
