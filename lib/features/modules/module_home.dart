import 'package:flutter/material.dart';

import '../../app/navigation.dart';
import '../../app/illustrations.dart';
import '../../app/theme.dart';
import '../foundation/foundation_service.dart';

class ModuleHome extends StatelessWidget {
  const ModuleHome({super.key, required this.service});
  final FoundationService service;
  @override
  Widget build(BuildContext context) {
    final s = service;
    final modules = <(String, String, String, String, Color, Color, bool)>[
      (
        '/shop',
        'Loja',
        'Vendas e stock',
        'shop',
        const Color(0xFF20C86A),
        const Color(0xFF007450),
        s.business!.commercial,
      ),
      (
        '/poultry',
        'Frangos',
        'Gestão avícola',
        'chicken',
        const Color(0xFFFFBB47),
        const Color(0xFFF08709),
        s.business!.poultry && s.can(Capability.poultry),
      ),
      (
        '/operations/debts',
        'Dívidas Gerais',
        'Controlo de dívidas',
        'debt',
        const Color(0xFFA65AFF),
        const Color(0xFF5924C5),
        s.business!.finance && s.can(Capability.finance),
      ),
      (
        '/pricing',
        'Precificar',
        'Serviços e produtos',
        'calculator',
        const Color(0xFF286C5C),
        const Color(0xFF123E35),
        true,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s.establishments.where((e) => e.active).length > 1) ...[
          DropdownButtonFormField<String>(
            initialValue: s.selectedEstablishmentId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Em que loja está?'),
            items: [
              for (final e in s.establishments.where((e) => e.active))
                DropdownMenuItem(value: e.id, child: Text(e.name)),
            ],
            onChanged: (v) {
              if (v != null) s.selectEstablishment(v);
            },
          ),
          const SizedBox(height: 16),
        ],
        LayoutBuilder(
          builder: (context, box) {
            final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
            final width = largeText ? box.maxWidth : (box.maxWidth - 14) / 2;
            return Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                for (final m in modules)
                  SizedBox(
                    width: width,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(23),
                        boxShadow: [
                          BoxShadow(
                            color: m.$6.withValues(alpha: .19),
                            blurRadius: 12,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: Material(
                        color: m.$6,
                        borderRadius: BorderRadius.circular(23),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () {
                            if (m.$7) {
                              openSection(context, m.$1);
                            } else if (s.can(Capability.settings)) {
                              openSection(context, '/settings');
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Peça ao responsável para activar este acesso.',
                                  ),
                                ),
                              );
                            }
                          },
                          child: Ink(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [m.$5, m.$6],
                              ),
                            ),
                            padding: const EdgeInsets.fromLTRB(12, 22, 12, 17),
                            child: Column(
                              children: [
                                IllustratedIcon(
                                  m.$4,
                                  size: width < 150 ? 79 : 100,
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  m.$2,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w700,
                                    shadows: [
                                      Shadow(
                                        color: Color(0x44000000),
                                        blurRadius: 4,
                                        offset: Offset(0, 1),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 7),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        m.$7 ? m.$3 : 'Activar acesso',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      m.$7
                                          ? Icons.arrow_forward_rounded
                                          : Icons.lock_outline,
                                      color: Colors.white,
                                      size: 21,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 26),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(
              colors: [Color(0xFFFFE0C3), Color(0xFFF8D5B9)],
            ),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.auto_graph_rounded,
                size: 44,
                color: KadurnoTheme.green,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  'Faça o seu negócio crescer\ncom Kadurno!',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.trending_up_rounded, size: 20),
            ],
          ),
        ),
      ],
    );
  }
}
