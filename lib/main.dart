import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/components.dart';
import 'app/providers.dart';
import 'app/theme.dart';
import 'core/database/open_database.dart';
import 'core/security/device_identity.dart';
import 'features/foundation/foundation_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _Bootstrap());
}

class _Bootstrap extends StatefulWidget {
  const _Bootstrap();
  @override
  State<_Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<_Bootstrap> {
  FoundationService? service;
  String? error;
  @override
  void initState() {
    super.initState();
    initialize();
  }

  Future<void> initialize() async {
    setState(() => error = null);
    final database = openDatabase();
    FoundationService? candidate;
    try {
      final id = await const DeviceIdentity().load();
      candidate = FoundationService(database, deviceId: id);
      await candidate.initialize();
      if (mounted) {
        setState(() => service = candidate);
      } else {
        candidate.dispose();
        await database.close();
      }
    } catch (_) {
      candidate?.dispose();
      await database.close();
      if (mounted) {
        setState(
          () => error = 'Não foi possível abrir o armazenamento local. Verifique o espaço disponível e o acesso ao armazenamento seguro. Os dados não foram apagados.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (service != null) {
      return ProviderScope(
        overrides: [foundationProvider.overrideWithValue(service!)],
        child: const KadurnoApp(),
      );
    }
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: KadurnoTheme.create(Brightness.light),
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: error == null
                ? const ContentSkeleton()
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(error!),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: initialize,
                        child: const Text('Tentar novamente'),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
