import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app/components.dart';
import '../../app/navigation.dart';
import '../../app/providers.dart';
import '../../core/errors/app_error.dart';
import '../foundation/foundation_service.dart';
import '../operations/operation_form.dart';
import '../products/media_tools.dart';
import 'local_transfer.dart';
import 'local_sync.dart';
import 'sync_merge.dart';

class SyncScreen extends ConsumerStatefulWidget {
  const SyncScreen({super.key});
  @override
  ConsumerState<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends ConsumerState<SyncScreen> {
  late final FoundationService s = ref.read(foundationProvider);
  LocalSync? server;
  SyncTicket? connection;
  Timer? polling;
  bool busy = false;
  String? account, message, last;
  @override
  void initState() {
    super.initState();
    s.addListener(sessionChanged);
    s.lastSyncTime().then((v) {
      if (mounted) setState(() => last = v);
    });
  }

  void sessionChanged() {
    if (s.configured && !s.signedIn) {
      polling?.cancel();
      server?.close();
      server = null;
    }
  }

  @override
  void dispose() {
    polling?.cancel();
    server?.close();
    s.removeListener(sessionChanged);
    super.dispose();
  }

  Future<void> run(Future<void> Function() fn) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await s.externalActivity(fn);
    } catch (e) {
      if (mounted) setState(() => message = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> host() async {
    if (account == null) {
      throw const AppError('Escolha quem vai usar o outro dispositivo.');
    }
    final hosts = await LocalTransfer.addresses();
    if (hosts.isEmpty) {
      throw const AppError(
        'Ligue o Wi-Fi ou crie um hotspot para os dois dispositivos.',
      );
    }
    String selected = hosts.first;
    if (hosts.length > 1 && mounted) {
      if (!await operationForm(
        context,
        'Rede partilhada',
        [
          OperationField(
            'host',
            'Endereço da rede',
            initial: selected,
            options: {for (final h in hosts) h: h},
          ),
        ],
        (v) async {
          selected = v['host']!;
        },
      )) {
        return;
      }
    }
    final user = s.users.firstWhere((u) => u.id == account);
    await server?.close();
    server = await LocalSync.start(
      host: selected,
      device: s.deviceId,
      business: s.business!.id,
      account: user.id,
      name: user.name,
      approve: (ip) async {
        if (!mounted || !s.isAdmin) return false;
        return await showDialog<bool>(
              context: context,
              barrierDismissible: false,
              builder: (ctx) => AlertDialog(
                title: const Text('Emparelhar dispositivo?'),
                content: Text(
                  'Autorizar $ip a sincronizar como ${user.name}? Confirme que é o dispositivo pretendido.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Recusar'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Emparelhar'),
                  ),
                ],
              ),
            ) ??
            false;
      },
      exchange: (input) async {
        final result = await s.acceptSync(input, user.id);
        if (mounted) {
          setState(() {
            last = DateTime.now().toIso8601String();
            message = 'Alterações recebidas e enviadas. Ambos os dispositivos serão actualizados.';
          });
        }
        return result;
      },
    );
    if (mounted) {
      setState(
        () => message = 'QR válido por 5 minutos. Mantenha esta tela aberta.',
      );
    }
  }

  Future<void> scan() async {
    final code = await scanCode(context);
    if (code == null) return;
    connection = SyncTicket.decode(code);
    await sync();
    if (!mounted || !s.signedIn) return;
    polling?.cancel();
    polling = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!mounted ||
          !s.signedIn ||
          connection == null ||
          connection!.transport.expires.isBefore(DateTime.now())) {
        polling?.cancel();
        return;
      }
      if (!busy) run(sync);
    });
  }

  Future<void> sync() async {
    final ticket = connection!;
    final request = await s.prepareSync(
      ticket.hostDevice,
      ticket.account,
      ticket.business,
    );
    late final Json response;
    try {
      response = await LocalSync.exchange(ticket, request);
    } on SyncConflict {
      await s.abandonPendingSync(ticket.hostDevice);
      polling?.cancel();
      rethrow;
    } on SyncRejected {
      await s.abandonPendingSync(ticket.hostDevice);
      polling?.cancel();
      rethrow;
    }
    try {
      await s.finishSync(request, response, ticket.hostDevice);
    } on SyncConflict {
      // The host has committed. Retain the request for its cached response.
      polling?.cancel();
      rethrow;
    }
    if (mounted) {
      setState(() {
        last = DateTime.now().toIso8601String();
        message = 'Sincronização concluída nos dois sentidos. Os dados estão actualizados.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: s.signedIn ? const AppMenu() : null,
    appBar: AppBar(
      leading: s.signedIn ? const AppNavigationLeading() : null,
      title: const Text('Sincronizar dispositivos'),
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.sync_rounded, size: 36),
              SizedBox(height: 12),
              Text(
                'Perto um do outro',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 8),
              Text(
                'Ligue os dois dispositivos ao mesmo Wi-Fi ou hotspot. O administrador mostra o QR e o outro dispositivo lê-o. Não precisa de internet.',
              ),
              SizedBox(height: 8),
              Text(
                'Compara as alterações dos dois lados. Vendas, lojas, lotes e históricos seguem nos dois sentidos. Conflitos ficam pendentes, sem apagar dados.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (last != null)
          Text(
            'Última sincronização: ${DateTime.parse(last!).toLocal().toString().substring(0, 16)}',
          ),
        if (busy) const LinearProgressIndicator(),
        if (message != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Semantics(liveRegion: true, child: Text(message!)),
          ),
        if (s.isAdmin) ...[
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: account,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Utilizador do outro dispositivo',
            ),
            items: [
              for (final u in s.users.where((u) => u.active))
                DropdownMenuItem(value: u.id, child: Text(u.name)),
            ],
            onChanged: busy ? null : (v) => setState(() => account = v),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: busy ? null : () => run(host),
            icon: const Icon(Icons.qr_code),
            label: const Text('Gerar QR de sincronização'),
          ),
        ],
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: busy ? null : () => run(scan),
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text('Ler QR do administrador'),
        ),
        if (connection != null)
          TextButton.icon(
            onPressed: busy ? null : () => run(sync),
            icon: const Icon(Icons.sync),
            label: const Text('Actualizar os dois dispositivos'),
          ),
        if (server != null) ...[
          const SizedBox(height: 16),
          Center(
            child: ColoredBox(
              color: Colors.white,
              child: QrImageView(data: server!.ticket.encode(), size: 260),
            ),
          ),
          const Text(
            'No primeiro emparelhamento, use um Kadurno sem negócio configurado. Depois trabalhe offline e volte aqui para trocar as actualizações.',
            textAlign: TextAlign.center,
          ),
        ],
      ],
    ),
  );
}
