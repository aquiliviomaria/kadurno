import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/components.dart';
import '../../app/theme.dart';
import '../../core/errors/app_error.dart';
import '../foundation/foundation_service.dart';
import 'phone.dart';

class ContactActions extends StatelessWidget {
  const ContactActions({
    super.key,
    required this.service,
    required this.phone,
    this.message = '',
    this.compact = false,
  });
  final FoundationService service;
  final String phone, message;
  final bool compact;

  Future<void> open(BuildContext context, String action) async {
    try {
      var body = message;
      if (action != 'call') {
        final result = await showDialog<String>(
          context: context,
          builder: (_) =>
              _MessageEditor(message: message, whatsapp: action == 'whatsapp'),
        );
        if (result == null || !context.mounted) return;
        body = result;
      }
      final uri = contactUri(phone, action, message: body);
      await service.externalActivity(() async {
        if (Platform.isAndroid) {
          await const MethodChannel('dev.kadurno/contacts')
              .invokeMethod<void>('open', {
                'action': action,
                'phone': normalizePhone(phone),
                'message': body,
                'uri': uri.toString(),
              });
        } else if (Platform.isLinux) {
          final result = await Process.run('xdg-open', [uri.toString()]);
          if (result.exitCode != 0) {
            throw const AppError(
              'Não existe uma aplicação disponível para esta acção.',
            );
          }
        } else {
          throw const AppError(
            'Estas acções estão disponíveis no Android e no Linux com uma aplicação compatível.',
          );
        }
      });
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is PlatformException
                  ? e.message ?? 'Não foi possível abrir a aplicação.'
                  : friendlyError(e),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 2,
    children: [
      for (final a in [
        ('call', 'Ligar', Icons.call_outlined),
        if (!compact) ('sms', 'SMS', Icons.sms_outlined),
        ('whatsapp', 'WhatsApp', Icons.chat_outlined),
      ])
        IconButton(
          tooltip: a.$2,
          onPressed: phone.isEmpty ? null : () => open(context, a.$1),
          icon: a.$1 == 'whatsapp'
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(Icons.chat_bubble_outline_rounded, size: 24),
                      Icon(Icons.call_rounded, size: 12),
                    ],
                  ),
                )
              : Icon(a.$3),
          color: KadurnoTheme.success,
        ),
    ],
  );
}

class _MessageEditor extends StatefulWidget {
  const _MessageEditor({required this.message, required this.whatsapp});
  final String message;
  final bool whatsapp;
  @override
  State<_MessageEditor> createState() => _MessageEditorState();
}

class _MessageEditorState extends State<_MessageEditor> {
  late final controller = TextEditingController(text: widget.message);
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    icon: const DialogEmblem(
      Icons.chat_bubble_rounded,
      color: Color(0xFF8043EA),
    ),
    title: const Text('Rever mensagem'),
    content: SizedBox(
      width: 440,
      child: TextField(
        controller: controller,
        minLines: 3,
        maxLines: 6,
        maxLength: 2000,
        decoration: const InputDecoration(
          labelText: 'Mensagem',
          helperText: 'Confirme o envio na aplicação que vai abrir.',
          helperMaxLines: 2,
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, controller.text),
        child: Text(widget.whatsapp ? 'Abrir WhatsApp' : 'Abrir SMS'),
      ),
    ],
  );
}
