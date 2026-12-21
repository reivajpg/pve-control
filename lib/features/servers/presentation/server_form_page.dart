import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/models/server_profile.dart';
import '../../../core/network/pve_api_client.dart';
import '../../../core/network/pve_api_exception.dart';
import '../../cluster/data/cluster_repository.dart';
import '../providers/server_providers.dart';

class ServerFormPage extends ConsumerStatefulWidget {
  final ServerProfile? existing;

  const ServerFormPage({super.key, this.existing});

  @override
  ConsumerState<ServerFormPage> createState() => _ServerFormPageState();
}

class _ServerFormPageState extends ConsumerState<ServerFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _hostController;
  late final TextEditingController _portController;
  late final TextEditingController _usernameController;
  late final TextEditingController _realmController;
  late final TextEditingController _tokenIdController;
  late final TextEditingController _secretController;

  late bool _useHttps;
  late bool _allowSelfSigned;
  late PveAuthType _authType;
  bool _obscureSecret = true;
  bool _isTesting = false;
  bool _isSaving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final s = widget.existing;
    _nameController = TextEditingController(text: s?.name ?? '');
    _hostController = TextEditingController(text: s?.host ?? '');
    _portController = TextEditingController(text: (s?.port ?? 8006).toString());
    _usernameController = TextEditingController(text: s?.username ?? 'root');
    _realmController = TextEditingController(text: s?.realm ?? 'pam');
    _tokenIdController = TextEditingController(text: s?.tokenId ?? '');
    _secretController = TextEditingController();
    _useHttps = s?.useHttps ?? true;
    _allowSelfSigned = s?.allowSelfSignedCert ?? true;
    _authType = s?.authType ?? PveAuthType.apiToken;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _hostController.dispose();
    _portController.dispose();
    _usernameController.dispose();
    _realmController.dispose();
    _tokenIdController.dispose();
    _secretController.dispose();
    super.dispose();
  }

  ServerProfile _buildProfile() {
    return ServerProfile(
      id: widget.existing?.id ?? const Uuid().v4(),
      name: _nameController.text.trim().isEmpty
          ? _hostController.text.trim()
          : _nameController.text.trim(),
      host: _hostController.text.trim(),
      port: int.tryParse(_portController.text.trim()) ?? 8006,
      useHttps: _useHttps,
      allowSelfSignedCert: _allowSelfSigned,
      authType: _authType,
      username: _usernameController.text.trim(),
      realm: _realmController.text.trim().isEmpty
          ? 'pam'
          : _realmController.text.trim(),
      tokenId: _authType == PveAuthType.apiToken
          ? _tokenIdController.text.trim()
          : null,
    );
  }

  Future<String> _resolveSecret() async {
    final typed = _secretController.text;
    if (typed.isNotEmpty) return typed;
    if (_isEdit) {
      final creds = await ref
          .read(serverStorageProvider)
          .getCredentials(widget.existing!.id);
      return creds.secret;
    }
    return '';
  }

  Future<void> _testConnection() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isTesting = true);
    try {
      final profile = _buildProfile();
      final secret = await _resolveSecret();
      final client = PveApiClient(
        server: profile,
        credentials: ServerCredentials(secret: secret),
      );
      if (profile.authType == PveAuthType.ticket) {
        await client.authenticate();
      }
      final version = await ClusterRepository(client).getVersion();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Conexión exitosa: Proxmox VE ${version.version} (release ${version.release})',
          ),
        ),
      );
    } on PveApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _isTesting = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);
    try {
      final profile = _buildProfile();
      final newSecret =
          _secretController.text.isEmpty ? null : _secretController.text;
      await ref
          .read(serverListProvider.notifier)
          .saveServer(profile, secret: newSecret);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Editar servidor' : 'Añadir servidor Proxmox'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Nombre visible',
                hintText: 'Ej. Homelab Principal',
                prefixIcon: Icon(Icons.dns_outlined),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextFormField(
                    controller: _hostController,
                    decoration: const InputDecoration(
                      labelText: 'Host o IP',
                      hintText: '192.168.1.10 o pve.local',
                      prefixIcon: Icon(Icons.lan_outlined),
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return 'Introduce el host o IP';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _portController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Puerto'),
                    validator: (v) {
                      final p = int.tryParse(v ?? '');
                      if (p == null || p < 1 || p > 65535) return 'Inválido';
                      return null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Usar HTTPS'),
              value: _useHttps,
              onChanged: (v) => setState(() => _useHttps = v),
            ),
            if (_useHttps)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Permitir certificado TLS autofirmado'),
                subtitle: const Text(
                  'Recomendado en instalaciones locales con el certificado por defecto de Proxmox.',
                ),
                value: _allowSelfSigned,
                onChanged: (v) => setState(() => _allowSelfSigned = v),
              ),
            const Divider(height: 28),
            Text(
              'Método de autenticación',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            SegmentedButton<PveAuthType>(
              segments: const [
                ButtonSegment(
                  value: PveAuthType.apiToken,
                  label: Text('API Token'),
                  icon: Icon(Icons.key_outlined),
                ),
                ButtonSegment(
                  value: PveAuthType.ticket,
                  label: Text('Usuario / TOTP'),
                  icon: Icon(Icons.password_outlined),
                ),
              ],
              selected: {_authType},
              onSelectionChanged: (sel) =>
                  setState(() => _authType = sel.first),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    controller: _usernameController,
                    decoration: const InputDecoration(
                      labelText: 'Usuario',
                      hintText: 'root',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _realmController,
                    decoration: const InputDecoration(
                      labelText: 'Realm',
                      hintText: 'pam / pve',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_authType == PveAuthType.apiToken) ...[
              TextFormField(
                controller: _tokenIdController,
                decoration: const InputDecoration(
                  labelText: 'Token ID',
                  hintText: 'Ej. mobile-admin',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Token ID requerido' : null,
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _secretController,
              obscureText: _obscureSecret,
              decoration: InputDecoration(
                labelText: _authType == PveAuthType.apiToken
                    ? 'Token Secret (UUID)'
                    : 'Contraseña',
                hintText: _isEdit ? 'Dejar vacío para mantener la actual' : null,
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureSecret
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _obscureSecret = !_obscureSecret),
                ),
              ),
              validator: (v) {
                if (!_isEdit && (v == null || v.isEmpty)) {
                  return 'Este campo es obligatorio';
                }
                return null;
              },
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isTesting || _isSaving ? null : _testConnection,
                    icon: _isTesting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.wifi_tethering),
                    label: const Text('Probar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: _isSaving ? null : _save,
                    icon: const Icon(Icons.save_outlined),
                    label: Text(_isEdit ? 'Guardar cambios' : 'Guardar servidor'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
