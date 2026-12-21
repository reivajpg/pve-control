import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:xterm/xterm.dart';

import '../../../core/theme/app_theme.dart';
import '../../guests/models/guest_models.dart';
import '../../servers/providers/server_providers.dart';
import '../data/termproxy_service.dart';

class TerminalPage extends ConsumerStatefulWidget {
  final TerminalTarget target;

  const TerminalPage({super.key, required this.target});

  @override
  ConsumerState<TerminalPage> createState() => _TerminalPageState();
}

enum _TerminalConnectionStatus { connecting, connected, disconnected, error }

class _TerminalPageState extends ConsumerState<TerminalPage> {
  late final Terminal _terminal;
  late final TerminalController _terminalController;
  TermProxySession? _session;

  _TerminalConnectionStatus _status = _TerminalConnectionStatus.connecting;
  String? _errorMessage;
  double _fontSize = 13.0;
  bool _ctrlModifier = false;

  @override
  void initState() {
    super.initState();
    _terminal = Terminal(maxLines: 5000);
    _terminalController = TerminalController();

    _terminal.onOutput = _handleTerminalInput;
    _terminal.onResize = (width, height, _, __) {
      _session?.sendResize(width, height);
    };

    WidgetsBinding.instance.addPostFrameCallback((_) => _connect());
  }

  void _handleTerminalInput(String data) {
    if (_ctrlModifier && data.length == 1) {
      final code = data.toUpperCase().codeUnitAt(0);
      if (code >= 65 && code <= 90) {
        final ctrlChar = String.fromCharCode(code - 64);
        _session?.sendInput(ctrlChar);
        setState(() => _ctrlModifier = false);
        return;
      }
    }
    _session?.sendInput(data);
  }

  Future<void> _connect() async {
    final client = ref.read(activeClientProvider);
    if (client == null) {
      setState(() {
        _status = _TerminalConnectionStatus.error;
        _errorMessage = 'No hay una sesión activa con Proxmox VE.';
      });
      return;
    }

    setState(() {
      _status = _TerminalConnectionStatus.connecting;
      _errorMessage = null;
    });

    _terminal.write('\r\n\x1b[36mConectando con ${widget.target.title}...\x1b[0m\r\n');

    final session = TermProxySession(client: client, target: widget.target);
    _session = session;

    try {
      await session.connect(
        initialCols: _terminal.viewWidth > 0 ? _terminal.viewWidth : 80,
        initialRows: _terminal.viewHeight > 0 ? _terminal.viewHeight : 24,
        onOutput: (chunk) => _terminal.write(chunk),
        onConnected: () {
          if (!mounted) return;
          setState(() => _status = _TerminalConnectionStatus.connected);
        },
        onDisconnected: (reason) {
          if (!mounted) return;
          if (reason != null) {
            _terminal.write('\r\n\x1b[33m[$reason]\x1b[0m\r\n');
          }
          setState(() => _status = _TerminalConnectionStatus.disconnected);
        },
      );
    } catch (e) {
      if (!mounted) return;
      final extraHint = widget.target.guestType == GuestType.qemu
          ? '\n\nNota: Las VMs QEMU necesitan un puerto serie (serial0) configurado en Proxmox para usar la terminal termproxy.'
          : '';
      setState(() {
        _status = _TerminalConnectionStatus.error;
        _errorMessage = '$e$extraHint';
      });
    }
  }

  Future<void> _pasteClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text != null && text.isNotEmpty) {
      _session?.sendInput(text);
    }
  }

  @override
  void dispose() {
    _session?.disconnect();
    _terminalController.dispose();
    super.dispose();
  }

  Color _statusColor() {
    switch (_status) {
      case _TerminalConnectionStatus.connected:
        return AppTheme.statusOnline;
      case _TerminalConnectionStatus.connecting:
        return AppTheme.statusWarning;
      case _TerminalConnectionStatus.disconnected:
      case _TerminalConnectionStatus.error:
        return AppTheme.statusDanger;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0E14),
      appBar: AppBar(
        backgroundColor: const Color(0xFF111620),
        foregroundColor: Colors.white,
        title: Row(
          children: [
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _statusColor(),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.target.title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Pegar',
            icon: const Icon(Icons.content_paste_rounded, size: 20),
            onPressed: _pasteClipboard,
          ),
          IconButton(
            tooltip: 'Reducir fuente',
            icon: const Icon(Icons.text_decrease_rounded, size: 20),
            onPressed: () =>
                setState(() => _fontSize = (_fontSize - 1).clamp(9, 22)),
          ),
          IconButton(
            tooltip: 'Aumentar fuente',
            icon: const Icon(Icons.text_increase_rounded, size: 20),
            onPressed: () =>
                setState(() => _fontSize = (_fontSize + 1).clamp(9, 22)),
          ),
          IconButton(
            tooltip: 'Reconectar',
            icon: const Icon(Icons.refresh_rounded, size: 20),
            onPressed: _connect,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: _status == _TerminalConnectionStatus.error
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.terminal_rounded,
                              size: 52,
                              color: AppTheme.statusDanger,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'No se pudo abrir la terminal',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _errorMessage ?? 'Error desconocido',
                              style: const TextStyle(color: Colors.white70),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: _connect,
                              icon: const Icon(Icons.refresh_rounded),
                              label: const Text('Reintentar'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : TerminalView(
                      _terminal,
                      controller: _terminalController,
                      autofocus: true,
                      deleteDetection: true,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      textStyle: TerminalStyle(fontSize: _fontSize),
                      theme: TerminalThemes.defaultTheme,
                    ),
            ),
            _buildAccessoryBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildAccessoryBar() {
    return Container(
      height: 46,
      decoration: const BoxDecoration(
        color: Color(0xFF151A23),
        border: Border(top: BorderSide(color: Color(0xFF232B3A))),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        children: [
          _KeyButton(label: 'ESC', onTap: () => _session?.sendInput('\x1b')),
          _KeyButton(label: 'TAB', onTap: () => _session?.sendInput('\t')),
          _KeyButton(
            label: 'CTRL',
            active: _ctrlModifier,
            onTap: () => setState(() => _ctrlModifier = !_ctrlModifier),
          ),
          _KeyButton(label: 'Ctrl+C', onTap: () => _session?.sendInput('\x03')),
          _KeyButton(label: 'Ctrl+D', onTap: () => _session?.sendInput('\x04')),
          _KeyButton(label: 'Ctrl+L', onTap: () => _session?.sendInput('\x0c')),
          _KeyButton(label: '↑', onTap: () => _session?.sendInput('\x1b[A')),
          _KeyButton(label: '↓', onTap: () => _session?.sendInput('\x1b[B')),
          _KeyButton(label: '←', onTap: () => _session?.sendInput('\x1b[D')),
          _KeyButton(label: '→', onTap: () => _session?.sendInput('\x1b[C')),
          _KeyButton(label: '|', onTap: () => _session?.sendInput('|')),
          _KeyButton(label: '/', onTap: () => _session?.sendInput('/')),
          _KeyButton(label: '~', onTap: () => _session?.sendInput('~')),
          _KeyButton(label: '-', onTap: () => _session?.sendInput('-')),
          _KeyButton(label: 'HOME', onTap: () => _session?.sendInput('\x1b[H')),
          _KeyButton(label: 'END', onTap: () => _session?.sendInput('\x1b[F')),
        ],
      ),
    );
  }
}

class _KeyButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool active;

  const _KeyButton({
    required this.label,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Material(
        color: active ? AppTheme.brandAccent : const Color(0xFF232B3A),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  color: active ? Colors.black : Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
