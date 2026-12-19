import 'package:flutter/material.dart';

import '../../app/components.dart';
import '../../app/motion.dart';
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
              onChanged: widget.service.isAdmin
                  ? (v) => setState(() => active = v)
                  : null,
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
              onChanged: widget.service.isAdmin
                  ? (v) => setState(() => active = v)
                  : null,
            ),
          if (role == 'ADMIN')
            const Text('O administrador tem todas as permissões.')
          else ...[
            const Text(
              'Permissões de consulta e escrita (apagar é exclusivo do administrador)',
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
    this.popup = false,
    this.saveLabel = 'Guardar',
  });
  final String title;
  final bool busy;
  final bool popup;
  final String saveLabel;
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
    final key = title.toLowerCase();
    final (icon, accent) = switch (key) {
      final t when t.contains('morrer') || t.contains('morte') => (
        Icons.heart_broken_rounded,
        const Color(0xFFE64E59),
      ),
      final t when t.contains('medic') || t.contains('vacina') => (
        Icons.medication_rounded,
        const Color(0xFF8043EA),
      ),
      final t when t.contains('ingrediente') => (
        Icons.restaurant_rounded,
        const Color(0xFFF59A16),
      ),
      final t when t.contains('ração') || t.contains('alimenta') => (
        Icons.grass_rounded,
        const Color(0xFFF59A16),
      ),
      final t
          when t.contains('pagamento') ||
              t.contains('vender') ||
              t.contains('venda') =>
        (Icons.payments_rounded, const Color(0xFF168A57)),
      final t when t.contains('produto') || t.contains('stock') => (
        Icons.inventory_2_rounded,
        const Color(0xFF3478F6),
      ),
      final t
          when t.contains('contacto') ||
              t.contains('pessoa') ||
              t.contains('utilizador') =>
        (Icons.person_add_alt_1_rounded, const Color(0xFF8043EA)),
      final t when t.contains('lote') || t.contains('frango') => (
        Icons.egg_rounded,
        const Color(0xFFF59A16),
      ),
      _ => (Icons.edit_note_rounded, const Color(0xFF168A57)),
    };
    final save = FilledButton.icon(
      onPressed: busy ? null : onSave,
      icon: Icon(busy ? Icons.hourglass_top_rounded : Icons.check_rounded),
      label: Text(busy ? 'A guardar…' : saveLabel),
    );
    final heading = Container(
      padding: EdgeInsets.all(popup ? 12 : 20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [accent.withValues(alpha: .15), const Color(0xFFFFF8F3)],
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: popup ? 42 : 58,
            child: MotionIllustration(child: DialogEmblem(icon, color: accent)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: popup ? 20 : 22,
                fontWeight: FontWeight.w800,
                height: 1.2,
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            tooltip: 'Cancelar',
            onPressed: busy ? null : () => Navigator.pop(context),
            style: IconButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF183B35),
            ),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
    return PopScope(
      canPop: !busy,
      child: !popup && MediaQuery.sizeOf(context).width < 600
          ? Dialog.fullscreen(
              child: Scaffold(
                body: SafeArea(
                  child: Column(
                    children: [
                      heading,
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: accent.withValues(alpha: .12),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: accent.withValues(alpha: .04),
                                  blurRadius: 20,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Material(
                              type: MaterialType.transparency,
                              child: content,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                bottomNavigationBar: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF183B35).withValues(alpha: .06),
                        blurRadius: 20,
                        offset: const Offset(0, -4),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    minimum: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                    child: save,
                  ),
                ),
              ),
            )
          : Dialog(
              insetPadding: EdgeInsets.symmetric(
                horizontal: popup ? 12 : 40,
                vertical: 24,
              ),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 600,
                  maxHeight: MediaQuery.sizeOf(context).height * .9,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    heading,
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
                        child: Material(
                          type: MaterialType.transparency,
                          child: content,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                      child: Row(
                        children: [
                          TextButton(
                            onPressed: busy
                                ? null
                                : () => Navigator.pop(context),
                            child: const Text('Cancelar'),
                          ),
                          const SizedBox(width: 16),
                          Expanded(child: save),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class SettingsForm extends StatefulWidget {
  const SettingsForm({super.key, required this.service, this.shopOnly = false});
  final bool shopOnly;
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
          const Text(
            'A sessão bloqueia por inactividade ou ao trocar de pessoa.',
          ),
          const SizedBox(height: 16),
          if (!widget.shopOnly && widget.service.isAdmin)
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
