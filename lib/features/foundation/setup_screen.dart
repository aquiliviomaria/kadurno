import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/components.dart';
import '../../app/illustrations.dart';
import '../../app/providers.dart';
import '../../core/errors/app_error.dart';
import 'foundation_service.dart';

class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key});
  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  final form = GlobalKey<FormState>();
  final business = TextEditingController(), name = TextEditingController();
  final password = TextEditingController(), confirm = TextEditingController();
  bool busy = false, poultry = false;
  String? error;
  @override
  void dispose() {
    for (final c in [business, name, password, confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (password.text != confirm.text) {
        throw const AppError('As senhas não coincidem.');
      }
      await ref
          .read(foundationProvider)
          .setup(
            SetupInput(
              business: business.text,
              establishment: business.text,
              name: name.text,
              username: 'responsavel',
              password: password.text,
              poultry: poultry,
            ),
          );
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const Brand(),
              const ShopIllustration(height: 145),
              const SizedBox(height: 20),
              Text(
                'Vamos começar',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              const Text('Só precisamos de dois nomes. Funciona sem Internet.'),
              const SizedBox(height: 24),
              Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    EntryField(name, 'O seu nome', hint: 'Por exemplo: Maria'),
                    EntryField(
                      business,
                      'Nome da loja ou banca',
                      hint: 'Por exemplo: Banca da Maria',
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      secondary: const Icon(Icons.egg_outlined),
                      title: const Text('Também crio frangos'),
                      value: poultry,
                      onChanged: busy
                          ? null
                          : (v) => setState(() => poultry = v),
                    ),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('Usar uma senha (opcional)'),
                      children: [
                        EntryField(
                          password,
                          'Senha (opcional)',
                          secret: true,
                          optional: true,
                          maxLength: 128,
                          hint: 'Se quiser uma senha, use pelo menos 8 caracteres.',
                        ),
                        EntryField(
                          confirm,
                          'Repita a senha',
                          secret: true,
                          optional: true,
                          maxLength: 128,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ErrorNotice(error),
                    FilledButton(
                      onPressed: busy ? null : save,
                      child: Text(busy ? 'A guardar…' : 'Começar'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: busy ? null : () => context.push('/sync'),
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Entrar por QR do administrador'),
              ),
              TextButton.icon(
                onPressed: busy ? null : () => context.push('/data'),
                icon: const Icon(Icons.restore),
                label: const Text('Já tenho dados guardados'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
