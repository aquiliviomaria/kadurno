import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/components.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../app/providers.dart';
import '../../core/database/database.dart';
import 'editors.dart';
import 'foundation_service.dart';
import '../operations/home_alerts.dart';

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
          appBar: AppBar(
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
                icon: const Icon(Icons.account_circle_outlined),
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
                    if (section == 'home') _Home(service),
                    if (section == 'more') _More(service),
                    if (section == 'establishments') _Establishments(service),
                    if (section == 'users') _Users(service),
                    if (section == 'audit') _Audit(service),
                    if (section == 'settings') SettingsForm(service: service),
                  ],
                ),
              ),
            ),
          ),
          bottomNavigationBar: PrimaryNavigation(
            selected: section == 'home' ? '/home' : '/more',
          ),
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

class _Home extends StatelessWidget {
  const _Home(this.service);
  final FoundationService service;
  @override
  Widget build(BuildContext context) {
    final b = service.business!;
    final tiles = <(String, String, String, IconData, Color)>[
      if ((b.commercial || b.poultry) && service.can(Capability.inventory))
        (
          '/operations/stock',
          'Compras',
          'O que entrou na loja',
          Icons.add_shopping_cart,
          KadurnoTheme.blue,
        ),
      if (b.finance && service.can(Capability.finance)) ...[
        (
          '/operations/debts',
          'Dívidas',
          'Quem falta pagar',
          Icons.account_balance_wallet_outlined,
          KadurnoTheme.debt,
        ),
        (
          '/operations/finance',
          'Dinheiro',
          'Entradas e gastos',
          Icons.payments_outlined,
          KadurnoTheme.success,
        ),
      ],
      if (b.poultry && service.can(Capability.poultry))
        (
          '/operations/poultry',
          'Frangos',
          'Cuidar da criação',
          Icons.egg_outlined,
          KadurnoTheme.orange,
        ),
      if (service.can(Capability.reports))
        (
          '/operations/reports',
          'Como vai o negócio?',
          'Ver ganhos e gastos',
          Icons.bar_chart_rounded,
          KadurnoTheme.purple,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Olá, ${service.currentUser!.name.split(' ').first}',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 4),
        Text(b.name, style: Theme.of(context).textTheme.titleMedium),
        if (service.establishments.where((e) => e.active).length > 1) ...[
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            key: ValueKey(service.selectedEstablishmentId),
            initialValue: service.selectedEstablishmentId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Em que loja está?'),
            items: [
              for (final e in service.establishments.where((e) => e.active))
                DropdownMenuItem(value: e.id, child: Text(e.name)),
            ],
            onChanged: (v) {
              if (v != null) service.selectEstablishment(v);
            },
          ),
        ],
        const SizedBox(height: 20),
        if (b.commercial && service.can(Capability.sales)) ...[
          FilledButton.icon(
            onPressed: () => context.go('/sales'),
            icon: const Icon(Icons.shopping_bag_outlined),
            label: const Text('Nova venda'),
          ),
          const SizedBox(height: 16),
        ],
        LayoutBuilder(
          builder: (context, bounds) {
            final single =
                bounds.maxWidth < 330 ||
                MediaQuery.textScalerOf(context).scale(14) > 20;
            final width = single ? bounds.maxWidth : (bounds.maxWidth - 12) / 2;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final t in tiles)
                  SizedBox(
                    width: width,
                    child: Card(
                      color: t.$5.withValues(alpha: .09),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => context.push(t.$1),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(t.$4, color: t.$5, size: 30),
                              const SizedBox(height: 12),
                              Text(
                                t.$2,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(
                                      color: t.$5,
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                              const SizedBox(height: 4),
                              Text(t.$3),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        HomeAlerts(service: service),
      ],
    );
  }
}

class _More extends StatelessWidget {
  const _More(this.s);
  final FoundationService s;
  @override
  Widget build(BuildContext context) {
    final b = s.business!;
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
        heading('No dia a dia'),
        item(
          '/operations/contacts',
          'Clientes e fornecedores',
          Icons.people_outline,
          KadurnoTheme.blue,
        ),
        if (b.commercial && s.can(Capability.sales))
          item(
            '/operations/sales_history',
            'Vendas feitas',
            Icons.receipt_long_outlined,
            KadurnoTheme.success,
          ),
        if (b.commercial || b.poultry)
          item(
            '/pricing',
            'Ajudar a escolher o preço',
            Icons.calculate_outlined,
            KadurnoTheme.purple,
          ),
        if (b.finance && s.can(Capability.finance))
          item(
            '/operations/cash',
            'Dinheiro na gaveta',
            Icons.account_balance_wallet_outlined,
            KadurnoTheme.orange,
          ),
        if (b.poultry && s.can(Capability.poultry)) ...[
          heading('Cuidar dos frangos'),
          item(
            '/operations/resources',
            'Rações e medicamentos',
            Icons.medication_outlined,
            KadurnoTheme.orange,
          ),
          item(
            '/operations/tasks',
            'Cuidados e equipamentos',
            Icons.checklist,
            KadurnoTheme.orange,
          ),
        ],
        if (s.can(Capability.establishments) ||
            s.currentUser!.role == 'ADMIN' ||
            s.can(Capability.settings) ||
            s.can(Capability.audit))
          heading('Organizar a aplicação'),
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
          item(
            '/data',
            'Guardar ou trazer dados',
            Icons.save_outlined,
            KadurnoTheme.blue,
          ),
        ],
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
          onPressed: () => edit(context),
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
              trailing: IconButton(
                tooltip: 'Editar ${e.name}',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => edit(context, e),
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
              trailing: IconButton(
                tooltip: 'Editar ${u.name}',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => edit(context, u),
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
