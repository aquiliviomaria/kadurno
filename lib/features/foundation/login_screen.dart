import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/components.dart';
import '../../app/providers.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final password = TextEditingController();
  String? userId, error;
  bool busy = false, visible = false;
  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  Future<void> login() async {
    if (userId == null) {
      setState(() => error = 'Escolha o seu nome.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref.read(foundationProvider).login(userId!, password.text);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          password.clear();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = ref.watch(foundationProvider);
    final selected = service.loginUsers
        .where((u) => u.id == userId)
        .firstOrNull;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: Brand(large: true)),
                  const SizedBox(height: 12),
                  const Text(
                    'Gestão simples. Negócios organizados.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 36),
                  SectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Quem vai usar o Kadurno?',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(service.business!.name),
                        const SizedBox(height: 24),
                        DropdownButtonFormField<String>(
                          initialValue: userId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Quem vai usar?',
                          ),
                          items: service.loginUsers
                              .map(
                                (u) => DropdownMenuItem(
                                  value: u.id,
                                  child: Text(u.name),
                                ),
                              )
                              .toList(),
                          onChanged: busy
                              ? null
                              : (v) => setState(() {
                                  userId = v;
                                  password.clear();
                                  error = null;
                                }),
                        ),
                        const SizedBox(height: 16),
                        if (selected?.requiresPassword == true)
                          TextField(
                            controller: password,
                            obscureText: !visible,
                            maxLength: 128,
                            autocorrect: false,
                            enableSuggestions: false,
                            onSubmitted: (_) {
                              if (!busy) login();
                            },
                            decoration: InputDecoration(
                              labelText: 'Senha',
                              counterText: '',
                              suffixIcon: IconButton(
                                tooltip: visible
                                    ? 'Ocultar senha'
                                    : 'Mostrar senha',
                                onPressed: () =>
                                    setState(() => visible = !visible),
                                icon: Icon(
                                  visible
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                ),
                              ),
                            ),
                          ),
                        if (selected != null && !selected.requiresPassword)
                          const Text('Basta tocar em Entrar.'),
                        ErrorNotice(error),
                        const SizedBox(height: 8),
                        FilledButton(
                          onPressed: busy ? null : login,
                          child: Text(busy ? 'A verificar…' : 'Entrar'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.lock_outline, size: 16),
                      SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Acesso local. Sem necessidade de Internet.',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
