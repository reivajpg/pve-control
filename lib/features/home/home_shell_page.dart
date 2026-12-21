import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../cluster/presentation/cluster_dashboard_page.dart';
import '../cluster/providers/cluster_providers.dart';
import '../guests/presentation/guests_list_page.dart';
import '../guests/providers/guest_providers.dart';
import '../servers/providers/server_providers.dart';
import '../settings/presentation/settings_page.dart';
import '../storage/presentation/storage_list_page.dart';
import '../storage/providers/storage_providers.dart';

class HomeShellPage extends ConsumerStatefulWidget {
  const HomeShellPage({super.key});

  @override
  ConsumerState<HomeShellPage> createState() => _HomeShellPageState();
}

class _HomeShellPageState extends ConsumerState<HomeShellPage> {
  int _selectedIndex = 0;
  bool _autoRefresh = true;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _refreshTimer?.cancel();
    if (!_autoRefresh) return;
    _refreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!mounted) return;
      _refreshCurrentTab();
    });
  }

  void _refreshCurrentTab() {
    if (_selectedIndex == 0) {
      ref.invalidate(clusterOverviewProvider);
    } else if (_selectedIndex == 1) {
      ref.invalidate(guestListProvider);
    } else if (_selectedIndex == 2) {
      ref.invalidate(allStoragesProvider);
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  String _tabTitle(String serverName) {
    switch (_selectedIndex) {
      case 0:
        return serverName;
      case 1:
        return 'VMs y Contenedores';
      case 2:
        return 'Almacenamiento';
      default:
        return 'Ajustes';
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeSession = ref.watch(sessionProvider).session;
    final serverName = activeSession?.profile.name ?? 'PVE Control';

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_tabTitle(serverName)),
            if (activeSession != null && _selectedIndex < 3)
              Text(
                'PVE ${activeSession.version.version} • ${activeSession.profile.displayEndpoint}',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
          ],
        ),
        actions: [
          if (_selectedIndex < 3)
            IconButton(
              tooltip: _autoRefresh
                  ? 'Auto-actualización activa (10s)'
                  : 'Auto-actualización pausada',
              icon: Icon(
                _autoRefresh
                    ? Icons.sync_rounded
                    : Icons.sync_disabled_rounded,
              ),
              onPressed: () {
                setState(() => _autoRefresh = !_autoRefresh);
                _startTimer();
              },
            ),
          IconButton(
            tooltip: 'Cambiar de servidor',
            icon: const Icon(Icons.dns_outlined),
            onPressed: () => ref.read(sessionProvider.notifier).disconnect(),
          ),
        ],
      ),
      body: IndexedStack(
        index: _selectedIndex,
        children: const [
          ClusterDashboardPage(),
          GuestsListPage(),
          StorageListPage(),
          SettingsPage(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard_rounded),
            label: 'Resumen',
          ),
          NavigationDestination(
            icon: Icon(Icons.computer_outlined),
            selectedIcon: Icon(Icons.computer_rounded),
            label: 'VMs / LXC',
          ),
          NavigationDestination(
            icon: Icon(Icons.storage_outlined),
            selectedIcon: Icon(Icons.storage_rounded),
            label: 'Storage',
          ),
          NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune_rounded),
            label: 'Ajustes',
          ),
        ],
      ),
    );
  }
}
