import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/components.dart';
import '../../app/motion.dart';
import '../../app/providers.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final password = TextEditingController();
  String? userId, error;
  bool busy = false, visible = false, choosingAccount = false;
  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  Future<void> login() async {
    if (userId == null) {
      setState(() {
        choosingAccount = true;
        error = null;
      });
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
          child: LayoutBuilder(
            builder: (context, box) {
              final compact = box.maxHeight < 600;
              final content = ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: compact
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                MotionIllustration(
                                  child: Image.asset(
                                    'assets/illustrations/basket-mark.png',
                                    width: 48,
                                    height: 48,
                                    excludeFromSemantics: true,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Brand(),
                              ],
                            )
                          : const Brand(large: true),
                    ),
                    SizedBox(height: compact ? 16 : 28),
                    SectionCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Bem-vindo de volta',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 16),
                          if (choosingAccount)
                            DropdownButtonFormField<String>(
                              initialValue: userId,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Entrar na conta',
                                hintText: 'Escolher utilizador',
                                prefixIcon: Icon(Icons.person_outline),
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
                    const Text(
                      'Gestão simples.\nNegócios organizados.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              );
              // No scrolling at ordinary phone sizes. Keep fields reachable when
              // the keyboard or accessibility text leaves very little height.
              return MotionEntrance(
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  padding: EdgeInsets.all(compact ? 16 : 24),
                  child: content,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
