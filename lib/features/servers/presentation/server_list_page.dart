import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/server_profile.dart';
import '../providers/server_providers.dart';
import 'server_form_page.dart';

class ServerListPage extends ConsumerStatefulWidget {
  const ServerListPage({super.key});

  @override
  ConsumerState<ServerListPage> createState() => _ServerListPageState();
}

class _ServerListPageState extends ConsumerState<ServerListPage> {
  Future<void> _connectToServer(ServerProfile server) async {
    final ok = await ref.read(sessionProvider.notifier).connect(server);
    if (!mounted) return;
    final state = ref.read(sessionProvider);
    if (!ok && state.needsTotp) {
      await _showTotpDialog(server);
    } else if (!ok && state.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(state.errorMessage!)),
      );
    }
  }

  Future<void> _showTotpDialog(ServerProfile server) async {
    final controller = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Verificación en dos pasos (TOTP)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Introduce el código de 6 dígitos para ${server.name}:'),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              autofocus: true,
              maxLength: 8,
              decoration: const InputDecoration(
                labelText: 'Código TOTP',
                hintText: '123456',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              ref.read(sessionProvider.notifier).cancelTotp();
              Navigator.of(ctx).pop(false);
            },
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Verificar'),
          ),
        ],
      ),
    );

    if (submitted == true && mounted) {
      final ok =
          await ref.read(sessionProvider.notifier).submitTotp(controller.text);
      if (!ok && mounted) {
        final err = ref.read(sessionProvider).errorMessage;
        if (err != null) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(err)));
        }
      }
    }
  }

  Future<void> _confirmDelete(ServerProfile server) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar servidor'),
        content: Text('¿Deseas eliminar "${server.name}" de tus servidores?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await ref.read(serverListProvider.notifier).deleteServer(server.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final serversAsync = ref.watch(serverListProvider);
    final session = ref.watch(sessionProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('PVE Control'),
      ),
      body: Stack(
        children: [
          serversAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Center(child: Text('Error al cargar: $err')),
            data: (servers) {
              if (servers.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.dns_rounded,
                          size: 64,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Sin servidores Proxmox VE',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Añade un nodo o clúster Proxmox VE usando un API Token o usuario con TOTP.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const ServerFormPage(),
                            ),
                          ),
                          icon: const Icon(Icons.add),
                          label: const Text('Añadir servidor'),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: servers.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final server = servers[index];
                  return Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      leading: CircleAvatar(
                        child: Icon(
                          server.authType == PveAuthType.apiToken
                              ? Icons.key_rounded
                              : Icons.person_rounded,
                        ),
                      ),
                      title: Text(
                        server.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${server.displayEndpoint} • ${server.fullUsername}',
                      ),
                      onTap: session.isConnecting
                          ? null
                          : () => _connectToServer(server),
                      trailing: PopupMenuButton<String>(
                        onSelected: (action) {
                          if (action == 'edit') {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ServerFormPage(existing: server),
                              ),
                            );
                          } else if (action == 'delete') {
                            _confirmDelete(server);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Editar')),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Eliminar'),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
          if (session.isConnecting)
            Container(
              color: Colors.black45,
              child: const Center(
                child: Card(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 16),
                        Text('Conectando con Proxmox VE...'),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const ServerFormPage()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Servidor'),
      ),
    );
  }
}
