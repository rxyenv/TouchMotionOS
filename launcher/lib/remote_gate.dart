import 'dart:async';

import 'package:flutter/material.dart';

import 'gamepad_navigator.dart';
import 'onboarding_state.dart';
import 'remote_service.dart';
import 'screens/organisation_screen.dart';

/// Handles Irusu setup for users who choose the Bluetooth remote.
class RemoteGate extends StatefulWidget {
  const RemoteGate({super.key, required this.onboarding});
  final Widget onboarding;

  @override
  State<RemoteGate> createState() => _RemoteGateState();
}

class _RemoteGateState extends State<RemoteGate> {
  RemoteStatus? _status;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (OnboardingState.remoteSetupSkipped) return;
    final status = await RemoteService.status();
    if (mounted) setState(() => _status = status);
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    if (OnboardingState.remoteSetupSkipped) {
      return OnboardingState.isDone
          ? const OrganisationScreen()
          : widget.onboarding;
    }
    if (status == null || !status.paired) {
      return _PairingScreen(
        onPaired: _refresh,
        onSkip: () => setState(OnboardingState.markRemoteSetupSkipped),
      );
    }
    if (!status.connected) {
      return _ReconnectScreen(
        onSkip: () => setState(OnboardingState.markRemoteSetupSkipped),
      );
    }
    if (!OnboardingState.remoteTutorialDone)
      return _RemoteTutorial(onDone: () => setState(() {}));
    return OnboardingState.isDone
        ? const OrganisationScreen()
        : widget.onboarding;
  }
}

class _PairingScreen extends StatefulWidget {
  const _PairingScreen({required this.onPaired, required this.onSkip});
  final Future<void> Function() onPaired;
  final VoidCallback onSkip;

  @override
  State<_PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<_PairingScreen> {
  List<RemoteDevice>? _devices;
  String? _error;
  bool _busy = false;

  Future<void> _scan() async {
    setState(() {
      _busy = true;
      _error = null;
      _devices = null;
    });
    final devices = await RemoteService.scan();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _devices = devices;
      if (devices == null) _error = 'Scan failed. Check Bluetooth.';
    });
  }

  Future<void> _pair(RemoteDevice device) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await RemoteService.pair(device.mac);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (error != null) _error = error;
    });
    if (error == null) await widget.onPaired();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(40),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.bluetooth_searching_rounded,
                  size: 84,
                  color: Color(0xFF7C3AED),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Connect remote',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 38, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Put the Irusu remote in pairing mode, then scan nearby Bluetooth devices.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 20, height: 1.4),
                ),
                const SizedBox(height: 22),
                FilledButton.icon(
                  autofocus: true,
                  onPressed: _busy ? null : _scan,
                  icon: const Icon(Icons.radar_rounded),
                  label: Text(_busy ? 'Scanning…' : 'Scan for remotes'),
                ),
                TextButton(
                  onPressed: _busy ? null : widget.onSkip,
                  child: const Text('Use a game controller'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.redAccent),
                  ),
                ],
                if (_devices != null) ...[
                  const SizedBox(height: 18),
                  Text(
                    _devices!.isEmpty
                        ? 'No devices found. Keep the remote in pairing mode and scan again.'
                        : 'Select your Irusu remote:',
                    textAlign: TextAlign.center,
                  ),
                  for (final device in _devices!)
                    ListTile(
                      title: Text(device.name),
                      subtitle: Text(device.mac),
                      trailing: FilledButton(
                        onPressed: _busy ? null : () => _pair(device),
                        child: const Text('Pair'),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _ReconnectScreen extends StatelessWidget {
  const _ReconnectScreen({required this.onSkip});

  final VoidCallback onSkip;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.bluetooth_disabled_rounded,
            size: 84,
            color: Color(0xFF7C3AED),
          ),
          const SizedBox(height: 24),
          const Text(
            'Reconnect remote',
            style: TextStyle(fontSize: 38, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 14),
          const Text(
            'Turn on the paired Irusu remote and keep it nearby.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20),
          ),
          const SizedBox(height: 24),
          OutlinedButton(
            autofocus: true,
            onPressed: onSkip,
            child: const Text('Use a game controller'),
          ),
        ],
      ),
    ),
  );
}

class _RemoteTutorial extends StatefulWidget {
  const _RemoteTutorial({required this.onDone});
  final VoidCallback onDone;
  @override
  State<_RemoteTutorial> createState() => _RemoteTutorialState();
}

class _RemoteTutorialState extends State<_RemoteTutorial> {
  final _needed = <RemoteAction>{
    RemoteAction.up,
    RemoteAction.down,
    RemoteAction.left,
    RemoteAction.right,
  };
  int _step = 0;

  bool _input(RemoteAction action) {
    if (_step == 0) {
      if (_needed.remove(action)) {
        setState(() {
          if (_needed.isEmpty) _step = 1;
        });
      }
      return true;
    }
    if (_step == 1 && action == RemoteAction.select) {
      setState(() => _step = 2);
      return true;
    }
    if (_step == 2 && action == RemoteAction.back) {
      OnboardingState.markRemoteTutorialDone();
      widget.onDone();
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final message = switch (_step) {
      0 => 'Move the stick up, down, left, and right (${4 - _needed.length}/4)',
      1 => 'Press Select on the focused button',
      _ => 'Press Back to return',
    };
    return Scaffold(
      backgroundColor: Colors.white,
      body: RemoteActionScope(
        onAction: _input,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.gamepad_rounded,
                size: 84,
                color: Color(0xFF7C3AED),
              ),
              const SizedBox(height: 24),
              const Text(
                'Let’s learn the remote',
                style: TextStyle(fontSize: 38, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              Text(message, style: const TextStyle(fontSize: 23)),
              const SizedBox(height: 28),
              FilledButton(
                autofocus: true,
                onPressed: () => _input(RemoteAction.select),
                child: const Text('Focused control'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
