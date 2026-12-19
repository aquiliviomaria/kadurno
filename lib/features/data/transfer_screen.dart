import '../../app/navigation.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app/components.dart';
import '../../app/providers.dart';
import '../../core/errors/app_error.dart';
import '../../core/security/backup_cipher.dart';
import '../foundation/foundation_service.dart';
import '../operations/operation_form.dart';
import '../products/media_tools.dart';
import 'data_screen.dart';
import 'local_transfer.dart';

class TransferScreen extends ConsumerStatefulWidget {
  const TransferScreen({super.key});
  @override
  ConsumerState<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends ConsumerState<TransferScreen> {
  FoundationService get service => ref.read(foundationProvider);
  LocalTransfer? transfer;
  bool busy = false;
  String? status;
  @override
  void initState() {
    super.initState();
    service.addListener(sessionChanged);
  }

  void sessionChanged() {
    if (service.configured && !service.signedIn) {
      transfer?.close();
      transfer = null;
    }
  }

  @override
  void dispose() {
    service.removeListener(sessionChanged);
    transfer?.close();
    super.dispose();
  }

  Future<void> run(Future<void> Function() fn) async {
    setState(() {
      busy = true;
      status = null;
    });
    try {
      await fn();
    } catch (e) {
      if (mounted) setState(() => status = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> send() async {
    final hosts = await LocalTransfer.addresses();
    if (hosts.isEmpty) {
      throw const AppError(
        'Ligue este dispositivo a uma rede Wi-Fi ou hotspot local.',
      );
    }
    var host = hosts.first;
    if (hosts.length > 1) {
      if (!mounted) return;
      final selected = await operationForm(
        context,
        'Escolher rede',
        [
          OperationField(
            'host',
            'Endereço na rede partilhada',
            initial: host,
            options: {for (final h in hosts) h: h},
          ),
        ],
        (v) async {
          host = v['host']!;
        },
      );
      if (!selected) return;
    }
    final key = transferSecret(),
        payload = await BackupCipher.encrypt(
          await service.exportSnapshot(),
          key,
        );
    if (!service.signedIn) throw const AppError('A sessão terminou.');
    await transfer?.close();
    transfer = await LocalTransfer.start(payload, key, host, (ip) async {
      if (!mounted || !service.signedIn) return false;
      return await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (c) => AlertDialog(
              icon: const DialogEmblem(
                Icons.devices_rounded,
                color: Color(0xFF3478F6),
              ),
              title: const Text('Autorizar envio?'),
              content: Text(
                'O dispositivo $ip pediu a cópia deste negócio. Confirme que é o dispositivo pretendido.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: const Text('Recusar'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: const Text('Enviar cópia'),
                ),
              ],
            ),
          ) ??
          false;
    });
  }

  Future<void> receive() async {
    final code = await scanCode(context);
    if (code == null) return;
    final ticket = TransferTicket.decode(code),
        bytes = await LocalTransfer.receive(TransferTicket.decode(code));
    final snapshot = await BackupCipher.decrypt(bytes, ticket.key);
    if (!mounted) return;
    await confirmRestore(context, service, snapshot);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: service.signedIn ? const AppMenu() : null,
    appBar: AppBar(
      leadingWidth: service.signedIn ? (56) : null,
      leading: service.signedIn ? const AppNavigationLeading() : null,
      title: const Text('Partilhar o negócio'),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const Text(
                'Ligue os dois dispositivos à mesma rede Wi-Fi ou hotspot. Não é necessária Internet. Só o administrador pode enviar ou substituir um negócio.',
              ),
              const SizedBox(height: 20),
              if (busy) const LinearProgressIndicator(),
              if (status != null)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(status!),
                ),
              if (service.configured)
                FilledButton.icon(
                  onPressed: busy ? null : () => run(send),
                  icon: const Icon(Icons.qr_code),
                  label: const Text('Criar código para enviar'),
                ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: busy ? null : () => run(receive),
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Receber de outro dispositivo'),
              ),
              if (transfer != null) ...[
                const SizedBox(height: 20),
                const Text(
                  'Código válido durante 5 minutos, para uma transferência. Mantenha esta página aberta e aprove o pedido no dispositivo de origem.',
                ),
                Center(
                  child: QrImageView(
                    data: transfer!.ticket.encode(),
                    size: 300,
                    backgroundColor: Colors.white,
                  ),
                ),
                ExpansionTile(
                  title: const Text('Código para introduzir manualmente'),
                  children: [SelectableText(transfer!.ticket.encode())],
                ),
                TextButton(
                  onPressed: () async {
                    await transfer?.close();
                    if (mounted) setState(() => transfer = null);
                  },
                  child: const Text('Cancelar envio'),
                ),
              ],
              const SizedBox(height: 20),
              const Text(
                'Esta função copia o estado completo do negócio. Os dados de origem são mantidos. Alterações posteriores em dois dispositivos não são combinadas automaticamente.',
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
