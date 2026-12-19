import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/components.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../app/providers.dart';
import '../../core/database/database.dart';
import 'editors.dart';
import '../operations/operation_form.dart';
import 'foundation_service.dart';
import '../modules/module_home.dart';

class WorkspaceScreen extends ConsumerWidget {
  const WorkspaceScreen({super.key, required this.section});
  final String section;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(foundationProvider);
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        if (!service.signedIn) return const SizedBox.shrink();
        return Scaffold(
          drawer: const AppMenu(),
          appBar: AppBar(
            leadingWidth: 56,
            leading: const AppNavigationLeading(),
            title: section == 'home'
                ? const Brand()
                : Text(
                    const {
                          'more': 'Mais',
                          'establishments': 'As minhas lojas',
                          'users': 'Quem me ajuda',
                          'audit': 'O que foi feito',
                          'settings': 'Definições',
                        }[section] ??
                        'Kadurno',
                  ),
            actions: [
              PopupMenuButton<String>(
                tooltip: 'A minha conta',
                icon: CircleAvatar(
                  radius: 16,
                  backgroundColor: const Color(0xFF367B68),
                  foregroundColor: Colors.white,
                  child: Text(
                    service.currentUser!.name.characters.first.toUpperCase(),
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
                onSelected: (_) => service.lock(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'switch',
                    child: Text('Trocar pessoa · ${service.currentUser!.name}'),
                  ),
                ],
              ),
            ],
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (section == 'home') ModuleHome(service: service),
                    if (section == 'more') _More(service),
                    if (section == 'establishments') _Establishments(service),
                    if (section == 'users') _Users(service),
                    if (section == 'audit') _Audit(service),
                    if (section == 'settings')
                      ListTile(
                        leading: const Icon(Icons.qr_code),
                        title: const Text('Sincronizar dispositivos'),
                        subtitle: const Text(
                          'Wi-Fi ou hotspot · nos dois sentidos',
                        ),
                        onTap: () => context.push('/sync'),
                      ),
                    if (section == 'settings')
                      SettingsForm(
                        service: service,
                        shopOnly:
                            GoRouterState.of(context)
                                .uri
                                .queryParameters['module'] ==
                            'shop',
                      ),
                  ],
                ),
              ),
            ),
          ),
          bottomNavigationBar: section == 'home'
              ? null
              : const PrimaryNavigation(selected: '/more'),
        );
      },
    );
  }
}

class _PageTitle extends StatelessWidget {
  const _PageTitle(this.title, this.subtitle);
  final String title, subtitle;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(subtitle),
      ],
    ),
  );
}

class _More extends StatelessWidget {
  const _More(this.s);
  final FoundationService s;
  @override
  Widget build(BuildContext context) {
    Widget item(String path, String title, IconData icon, Color color) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            child: ListTile(
              leading: Icon(icon, color: color),
              title: Text(title),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(path),
            ),
          ),
        );
    Widget heading(String label) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 12),
      child: Text(label, style: Theme.of(context).textTheme.titleMedium),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s.can(Capability.establishments) ||
            s.currentUser!.role == 'ADMIN' ||
            s.can(Capability.settings) ||
            s.can(Capability.audit))
          heading('Sistema'),
        if (s.can(Capability.establishments))
          item(
            '/establishments',
            'As minhas lojas',
            Icons.storefront_outlined,
            KadurnoTheme.blue,
          ),
        if (s.currentUser!.role == 'ADMIN') ...[
          item(
            '/users',
            'Quem me ajuda',
            Icons.group_outlined,
            KadurnoTheme.purple,
          ),
          heading('Dados'),
          item(
            '/data',
            'Guardar ou trazer dados',
            Icons.save_outlined,
            KadurnoTheme.blue,
          ),
        ],
        item(
          '/sync',
          'Sincronizar dispositivos',
          Icons.sync,
          KadurnoTheme.blue,
        ),
        item(
          '/records',
          'Registos e histórico',
          Icons.manage_history,
          KadurnoTheme.green,
        ),
        if (s.can(Capability.audit))
          item('/audit', 'O que foi feito', Icons.history, KadurnoTheme.purple),
        if (s.can(Capability.settings))
          item('/settings', 'Definições', Icons.tune, KadurnoTheme.blue),
      ],
    );
  }
}

class _Establishments extends StatelessWidget {
  const _Establishments(this.service);
  final FoundationService service;
  Future<void> edit(BuildContext context, [Establishment? value]) =>
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => EstablishmentEditor(service: service, value: value),
      );
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _PageTitle(
        'Cada local, organizado',
        'Adicione outro local só se tiver mais de uma loja.',
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          onPressed: service.isAdmin ? () => edit(context) : null,
          icon: const Icon(Icons.add),
          label: const Text('Adicionar loja'),
        ),
      ),
      const SizedBox(height: 20),
      for (final e in service.establishments)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 12,
              ),
              leading: const Icon(Icons.storefront_outlined),
              title: Text(e.name),
              subtitle: Text(
                '${e.location.isEmpty ? 'Sem localização' : e.location} · ${e.active ? 'Activo' : 'Inactivo'}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Editar ${e.name}',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => edit(context, e),
                  ),
                  if (service.isAdmin && e.active)
                    IconButton(
                      tooltip: 'Apagar / desactivar ${e.name}',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => operationForm(
                        context,
                        'Apagar / desactivar loja',
                        [const OperationField('reason', 'Motivo')],
                        (v) => service.saveEstablishment(
                          id: e.id,
                          name: e.name,
                          location: e.location,
                          active: false,
                          reason: v['reason']!,
                        ),
                        explanation: 'A loja deixa de estar activa. As vendas e o histórico são conservados.',
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}

class _Users extends StatelessWidget {
  const _Users(this.service);
  final FoundationService service;
  Future<void> edit(BuildContext context, [UserSummary? user]) async {
    try {
      final grants = user == null
          ? <Capability>{}
          : await service.permissionsFor(user.id);
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) =>
              UserEditor(service: service, value: user, grants: grants),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _PageTitle('Quem me ajuda', 'Cada pessoa entra com o seu nome.'),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          onPressed: () => edit(context),
          icon: const Icon(Icons.person_add_outlined),
          label: const Text('Adicionar pessoa'),
        ),
      ),
      const SizedBox(height: 20),
      for (final u in service.users)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 12,
              ),
              leading: CircleAvatar(
                child: Text(u.name.characters.first.toUpperCase()),
              ),
              title: Text(u.name),
              subtitle: Text(
                '${{'ADMIN': 'Responsável', 'MANAGER': 'Ajuda a gerir', 'SELLER': 'Faz vendas'}[u.role]} · ${u.active ? 'Pode entrar' : 'Acesso desligado'}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Editar ${u.name}',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => edit(context, u),
                  ),
                  if (u.active && u.id != service.currentUser!.id)
                    IconButton(
                      tooltip: 'Apagar / desactivar ${u.name}',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => operationForm(
                        context,
                        'Apagar / desactivar utilizador',
                        [const OperationField('reason', 'Motivo')],
                        (v) async {
                          final grants = await service.permissionsFor(u.id);
                          await service.saveUser(
                            id: u.id,
                            name: u.name,
                            username: u.username,
                            role: u.role,
                            active: false,
                            grants: grants,
                            reason: v['reason']!,
                          );
                        },
                        explanation: 'O acesso fica desactivado. Os registos e a autoria ficam no histórico.',
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}

class _Audit extends StatelessWidget {
  const _Audit(this.service);
  final FoundationService service;
  static const labels = {
    'business.created': 'Negócio criado',
    'business.updated': 'Definições alteradas',
    'user.created': 'Utilizador criado',
    'user.updated': 'Utilizador alterado',
    'establishment.created': 'Loja criada',
    'establishment.updated': 'Loja alterada',
    'auth.login': 'Entrada na aplicação',
    'auth.logout': 'Saída da aplicação',
    'auth.failed': 'Tentativa de acesso falhada',
    'product.created': 'Produto criado',
    'product.updated': 'Produto alterado',
  };
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _PageTitle(
        'Um histórico transparente',
        'Últimos 200 registos deste dispositivo. As operações não podem ser editadas.',
      ),
      if (service.audit.isEmpty)
        const SectionCard(child: Text('Ainda não existem registos.')),
      for (final event in service.audit)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Card(
            child: ExpansionTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: Text(labels[event.action] ?? 'Alteração guardada'),
              subtitle: Text(
                '${event.createdAt.toLocal().toString().substring(0, 19)} · ${service.loginUsers.where((u) => u.id == event.userId).firstOrNull?.name ?? 'Pessoa da equipa'}',
              ),
            ),
          ),
        ),
    ],
  );
}
