import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/server_profile.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/widgets/metric_bar.dart';
import '../../servers/providers/server_providers.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeSession = ref.watch(sessionProvider).session;
    final themeMode = ref.watch(themeModeProvider);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (activeSession != null) ...[
          const SectionHeader(title: 'Servidor conectado'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor:
                        Theme.of(context).colorScheme.primary.withAlpha(30),
                    child: Icon(
                      Icons.dns_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  title: Text(
                    activeSession.profile.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${activeSession.profile.displayEndpoint}\n'
                    'Proxmox VE ${activeSession.version.version} • '
                    '${activeSession.profile.authType == PveAuthType.apiToken ? 'API Token' : 'Ticket / TOTP'}',
                  ),
                  isThreeLine: true,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.swap_horiz_rounded),
                  title: const Text('Cambiar de servidor'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => ref.read(sessionProvider.notifier).disconnect(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
        const SectionHeader(title: 'Apariencia'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tema de la aplicación',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.dark,
                        label: Text('Oscuro'),
                        icon: Icon(Icons.dark_mode_outlined),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        label: Text('Claro'),
                        icon: Icon(Icons.light_mode_outlined),
                      ),
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text('Sistema'),
                        icon: Icon(Icons.settings_brightness_outlined),
                      ),
                    ],
                    selected: {themeMode},
                    onSelectionChanged: (sel) {
                      ref
                          .read(themeModeProvider.notifier)
                          .setThemeMode(sel.first);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        const SectionHeader(title: 'Acerca de'),
        const Card(
          child: Column(
            children: [
              ListTile(
                leading: Icon(Icons.info_outline_rounded),
                title: Text('PVE Control'),
                subtitle: Text('Versión 1.1.0 • Cliente Proxmox VE (/api2/json)'),
              ),
              Divider(height: 1),
              ListTile(
                leading: Icon(Icons.terminal_rounded),
                title: Text('Terminal integrada'),
                subtitle: Text(
                  'Protocolo oficial termproxy WebSocket para nodos, LXC y QEMU serial0.',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
