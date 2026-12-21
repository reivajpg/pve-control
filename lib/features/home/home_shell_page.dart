import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../cluster/presentation/cluster_dashboard_page.dart';
import '../cluster/providers/cluster_providers.dart';
import '../guests/presentation/guests_list_page.dart';
import '../guests/providers/guest_providers.dart';
import '../servers/providers/server_providers.dart';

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
      if (_selectedIndex == 0) {
        ref.invalidate(clusterOverviewProvider);
      } else {
        ref.invalidate(guestListProvider);
      }
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeSession = ref.watch(sessionProvider).session;
    final serverName = activeSession?.profile.name ?? 'Proxmox VE';

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(serverName),
            if (activeSession != null)
              Text(
                'PVE ${activeSession.version.version} • ${activeSession.profile.displayEndpoint}',
                style: Theme.of(context).textTheme.labelSmall,
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: _autoRefresh
                ? 'Auto-actualización activa (10s)'
                : 'Auto-actualización pausada',
            icon: Icon(
              _autoRefresh ? Icons.sync_rounded : Icons.sync_disabled_rounded,
            ),
            onPressed: () {
              setState(() => _autoRefresh = !_autoRefresh);
              _startTimer();
            },
          ),
          IconButton(
            tooltip: 'Cambiar de servidor',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => ref.read(sessionProvider.notifier).disconnect(),
          ),
        ],
      ),
      body: IndexedStack(
        index: _selectedIndex,
        children: const [
          ClusterDashboardPage(),
          GuestsListPage(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.hub_outlined),
            selectedIcon: Icon(Icons.hub_rounded),
            label: 'Clúster',
          ),
          NavigationDestination(
            icon: Icon(Icons.computer_outlined),
            selectedIcon: Icon(Icons.computer_rounded),
            label: 'VMs / LXC',
          ),
        ],
      ),
    );
  }
}
