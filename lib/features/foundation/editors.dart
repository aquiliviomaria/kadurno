import 'package:flutter/material.dart';

import '../../app/components.dart';
import '../../core/database/database.dart';
import '../../core/money/money.dart';
import '../../core/errors/app_error.dart';
import 'foundation_service.dart';

class EstablishmentEditor extends StatefulWidget {
  const EstablishmentEditor({super.key, required this.service, this.value});
  final FoundationService service;
  final Establishment? value;
  @override
  State<EstablishmentEditor> createState() => _EstablishmentEditorState();
}

class _EstablishmentEditorState extends State<EstablishmentEditor> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.value?.name);
  late final location = TextEditingController(text: widget.value?.location);
  late bool active = widget.value?.active ?? true;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    name.dispose();
    location.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.service.saveEstablishment(
        id: widget.value?.id,
        name: name.text,
        location: location.text,
        active: active,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: widget.value == null ? 'Nova loja ou banca' : 'Editar loja ou banca',
    busy: busy,
    onSave: save,
    error: error,
    child: Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          EntryField(name, 'Nome da loja ou banca'),
          EntryField(
            location,
            'Localização (opcional)',
            optional: true,
            maxLength: 200,
          ),
          if (widget.value != null)
            SwitchListTile(
              title: const Text('Esta loja está aberta'),
              subtitle: const Text('O histórico é mantido quando desactivado.'),
              value: active,
              onChanged: (v) => setState(() => active = v),
            ),
        ],
      ),
    ),
  );
}

class UserEditor extends StatefulWidget {
  const UserEditor({
    super.key,
    required this.service,
    this.value,
    this.grants = const {},
  });
  final FoundationService service;
  final UserSummary? value;
  final Set<Capability> grants;
  @override
  State<UserEditor> createState() => _UserEditorState();
}

class _UserEditorState extends State<UserEditor> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.value?.name);
  late final username = TextEditingController(
    text:
        widget.value?.username ??
        'pessoa_${DateTime.now().microsecondsSinceEpoch}',
  );
  final password = TextEditingController(), confirm = TextEditingController();
  late String role = widget.value?.role ?? 'SELLER';
  late bool active = widget.value?.active ?? true;
  late Set<Capability> grants = {...widget.grants};
  bool busy = false;
  bool removePassword = false;
  String? error;
  @override
  void dispose() {
    for (final c in [name, username, password, confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    if (password.text != confirm.text) {
      setState(() => error = 'As senhas não coincidem.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.service.saveUser(
        id: widget.value?.id,
        name: name.text,
        username: username.text,
        role: role,
        password: password.text,
        removePassword: removePassword,
        active: active,
        grants: grants,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: widget.value == null ? 'Adicionar pessoa' : 'Editar pessoa',
    busy: busy,
    onSave: save,
    error: error,
    child: Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EntryField(name, 'Nome completo'),
          choiceField(
            label: 'O que pode fazer?',
            value: role,
            options: const {
              'ADMIN': 'Responsável por tudo',
              'MANAGER': 'Ajudar a gerir',
              'SELLER': 'Registar vendas',
            },
            onChanged: (v) => setState(() => role = v),
          ),
          if (widget.value?.requiresPassword == true)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Permitir entrada sem senha'),
              subtitle: const Text(
                'Quem tiver acesso a este dispositivo poderá entrar neste perfil.',
              ),
              value: removePassword,
              onChanged: (v) => setState(() {
                removePassword = v;
                password.clear();
                confirm.clear();
              }),
            ),
          if (!removePassword) ...[
            EntryField(
              password,
              widget.value == null
                  ? 'Senha (opcional)'
                  : 'Nova senha (opcional)',
              secret: true,
              optional: true,
              maxLength: 128,
              hint: widget.value == null
                  ? 'Deixe vazio para entrar pelo nome. Senha: pelo menos 8 caracteres.'
                  : 'Deixe vazio para manter a opção de acesso actual.',
            ),
            EntryField(
              confirm,
              'Repita a senha',
              secret: true,
              optional: true,
              maxLength: 128,
            ),
          ],
          if (widget.value != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Utilizador activo'),
              value: active,
              onChanged: (v) => setState(() => active = v),
            ),
          if (role == 'ADMIN')
            const Text('O administrador tem todas as permissões.')
          else ...[
            const Text(
              'Permissões adicionais',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            for (final capability in Capability.values.where(
              (c) => c != Capability.users,
            ))
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(capability.label),
                value: grants.contains(capability),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    grants.add(capability);
                  } else {
                    grants.remove(capability);
                  }
                }),
              ),
          ],
        ],
      ),
    ),
  );
}

class EditorFrame extends StatelessWidget {
  const EditorFrame({
    super.key,
    required this.title,
    required this.busy,
    required this.onSave,
    required this.child,
    this.error,
  });
  final String title;
  final bool busy;
  final VoidCallback onSave;
  final Widget child;
  final String? error;
  @override
  Widget build(BuildContext context) {
    final content = AbsorbPointer(
      absorbing: busy,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [child, ErrorNotice(error)],
      ),
    );
    final save = FilledButton(
      onPressed: busy ? null : onSave,
      child: Text(busy ? 'A guardar…' : 'Guardar'),
    );
    return PopScope(
      canPop: !busy,
      child: MediaQuery.sizeOf(context).width < 600
          ? Dialog.fullscreen(
              child: Scaffold(
                appBar: AppBar(
                  title: Text(title),
                  leading: IconButton(
                    tooltip: 'Cancelar',
                    onPressed: busy ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ),
                body: SafeArea(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: content,
                  ),
                ),
                bottomNavigationBar: SafeArea(
                  minimum: const EdgeInsets.all(16),
                  child: save,
                ),
              ),
            )
          : AlertDialog(
              title: Text(title),
              content: SizedBox(
                width: 520,
                child: SingleChildScrollView(child: content),
              ),
              actions: [
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
                save,
              ],
            ),
    );
  }
}

class SettingsForm extends StatefulWidget {
  const SettingsForm({super.key, required this.service});
  final FoundationService service;
  @override
  State<SettingsForm> createState() => _SettingsFormState();
}

class _SettingsFormState extends State<SettingsForm> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.service.business!.name);
  late String currency = widget.service.business!.currency,
      rounding = widget.service.business!.rounding;
  late bool commercial = widget.service.business!.commercial,
      poultry = widget.service.business!.poultry,
      finance = widget.service.business!.finance;
  late int minutes = widget.service.business!.autoLockMinutes;
  final margin = TextEditingController(text: '5');
  @override
  void initState() {
    super.initState();
    widget.service
        .records('settings')
        .then((r) {
          if (mounted && r.isNotEmpty && margin.text == '5') {
            margin.text = Money(r.first.number('margin')).format('').trim();
          }
        })
        .catchError((Object e) {
          if (mounted) setState(() => error = friendlyError(e));
        });
  }

  bool busy = false;
  String? error, success;
  @override
  void dispose() {
    name.dispose();
    margin.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
      success = null;
    });
    try {
      final basisPoints = Money.parse(margin.text).minor;
      if (basisPoints >= 10000) {
        throw const AppError('A margem deve ser inferior a 100%.');
      }
      await widget.service.saveSettings(
        name: name.text,
        currency: currency,
        rounding: rounding,
        commercial: commercial,
        poultry: poultry,
        finance: finance,
        autoLockMinutes: minutes,
        defaultMargin: basisPoints,
      );
      if (mounted) {
        setState(() => success = 'Definições guardadas neste dispositivo.');
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SectionCard(
    child: Form(
      key: form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EntryField(name, 'Nome do negócio'),
          EntryField(
            margin,
            'Margem inicial dos produtos (%)',
            hint: 'Sugestão para novos produtos. Pode ajustar em cada produto.',
          ),
          choiceField(
            label: 'Moeda',
            value: currency,
            options: currencies,
            onChanged: (v) => setState(() => currency = v),
          ),
          choiceField(
            label: 'Arredondamento de preços',
            value: rounding,
            options: roundings,
            onChanged: (v) => setState(() => rounding = v),
          ),
          choiceField(
            label: 'Bloqueio por inactividade',
            value: minutes,
            options: const {
              1: '1 minuto',
              5: '5 minutos',
              10: '10 minutos',
              15: '15 minutos',
            },
            onChanged: (v) => setState(() => minutes = v),
          ),
          const Text('A sessão também bloqueia ao sair da aplicação.'),
          const SizedBox(height: 16),
          ModuleChoices(
            commercial: commercial,
            poultry: poultry,
            finance: finance,
            onCommercial: (v) => setState(() => commercial = v),
            onPoultry: (v) => setState(() => poultry = v),
            onFinance: (v) => setState(() => finance = v),
          ),
          ErrorNotice(error),
          if (success != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Semantics(liveRegion: true, child: Text(success!)),
            ),
          FilledButton(
            onPressed: busy ? null : save,
            child: Text(busy ? 'A guardar…' : 'Guardar definições'),
          ),
        ],
      ),
    ),
  );
}
