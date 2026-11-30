import 'dart:async';

import 'package:flutter/material.dart';

import '../gamepad_navigator.dart';
import '../network_service.dart';
import '../widgets/focusable_tap.dart';
import '../widgets/power_button.dart';
import '../widgets/on_screen_keyboard.dart';

class WifiOnboardingScreen extends StatefulWidget {
  const WifiOnboardingScreen({
    super.key,
    required this.onContinue,
    this.onBack,
    this.networkService = const NetworkService(),
  });

  final VoidCallback onContinue;
  final VoidCallback? onBack;
  final NetworkService networkService;

  @override
  State<WifiOnboardingScreen> createState() => _WifiOnboardingScreenState();
}

class _WifiOnboardingScreenState extends State<WifiOnboardingScreen> {
  static const _ink = Color(0xFF1C1C1E);
  static const _lavender = Color(0xFFF2E7FA);
  static const _lavenderDeep = Color(0xFFE3CDF6);
  List<WifiNetwork> _networks = [];
  List<NetworkInterface> _interfaces = [];
  String? _iface;
  String? _error;
  String? _statusError;
  bool _scanning = false;
  bool _secured = true;
  bool _refreshing = false;
  bool _checking = false;
  bool _statusKnown = false;
  Timer? _statusTimer;
  final _joinFocus = FocusNode();
  final _refreshFocus = FocusNode();
  final _continueFocus = FocusNode();

  bool get _hasConnection => _interfaces.any((iface) => iface.connected);
  bool get _hasEthernet =>
      _interfaces.any((iface) => !iface.isWifi && iface.connected);
  NetworkInterface? get _wifi {
    for (final iface in _interfaces) {
      if (iface.name == _iface) return iface;
    }
    return null;
  }

  String? get _connectedNetwork =>
      _wifi?.connected == true ? _wifi?.ssid : null;

  @override
  void initState() {
    super.initState();
    _scan();
    _statusTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!_scanning && !_connecting && !_checking) _refreshStatus();
    });
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    _joinFocus.dispose();
    _refreshFocus.dispose();
    _continueFocus.dispose();
    super.dispose();
  }

  Future<bool> _refreshStatus() async {
    if (_refreshing) return false;
    _refreshing = true;
    try {
      final interfaces = await widget.networkService.status();
      if (!mounted) return false;
      final wifi = interfaces.where((iface) => iface.isWifi).toList();
      // Prefer an adapter that is already connected, retaining the selected
      // adapter while it is available so a scan and join use the same radio.
      final selected =
          wifi.where((iface) => iface.name == _iface).firstOrNull ??
          wifi.where((iface) => iface.connected).firstOrNull ??
          wifi.firstOrNull;
      setState(() {
        _interfaces = interfaces;
        _statusKnown = true;
        _statusError = null;
        if (_iface != selected?.name) {
          _networks = [];
          _selectedNetwork = null;
          _password = '';
        }
        _iface = selected?.name;
      });
      return true;
    } on Exception catch (error) {
      if (mounted) {
        setState(() {
          _interfaces = [];
          _statusKnown = false;
          _statusError = error.toString();
        });
      }
      return false;
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _scan() async {
    if (_scanning || _connecting || _refreshing || _checking) return;
    setState(() {
      _scanning = true;
      _error = null;
    });
    try {
      if (!await _refreshStatus() || !mounted) return;
      final iface = _iface;
      if (iface == null) return;
      final networks = await widget.networkService.scan(iface);
      if (!mounted) return;
      setState(() => _networks = networks);
      // Refresh after scanning; the initial snapshot may already be stale.
      await _refreshStatus();
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() => _scanning = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted ||
              _refreshFocus.enclosingScope?.hasPrimaryFocus != true) {
            return;
          }
          (_hasConnection ? _continueFocus : _refreshFocus).requestFocus();
        });
      }
    }
  }

  Future<void> _continue() async {
    if (_connecting || _scanning || _checking || _refreshing) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    final refreshed = await _refreshStatus();
    if (!mounted) return;
    setState(() => _checking = false);
    if (refreshed && _hasConnection) {
      widget.onContinue();
    } else if (refreshed) {
      setState(
        () => _error = 'Connection lost. Connect to a network to continue.',
      );
    }
  }

  String? _selectedNetwork;
  String _password = '';
  bool _connecting = false;

  void _chooseNetwork(String name, bool secured) {
    if (_connecting || _scanning || _checking) return;
    setState(() {
      _selectedNetwork = name;
      _password = '';
      _secured = secured;
      _error = null;
    });
    _joinFocus.requestFocus();
  }

  Future<void> _connect() async {
    if ((_secured && _password.isEmpty) ||
        _connecting ||
        _refreshing ||
        _scanning ||
        _iface == null)
      return;
    final ssid = _selectedNetwork;
    if (ssid == null) return;
    setState(() {
      _connecting = true;
      _error = null;
    });
    try {
      final iface = _iface!;
      await widget.networkService.connect(
        iface,
        ssid,
        _secured ? _password : null,
      );
      // Association is followed by DHCP. Confirm the selected SSID and address
      // instead of painting a successful connection from the command result.
      for (var attempt = 0; attempt < 40; attempt++) {
        if (!mounted) return;
        if (!await _refreshStatus()) return;
        if (_wifi?.name == iface &&
            _wifi?.ssid == ssid &&
            _wifi?.connected == true) {
          setState(() {
            _selectedNetwork = null;
            _password = '';
          });
          _continueFocus.requestFocus();
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      throw const NetworkException(
        'Joined Wi-Fi but no network address was received. Check the router and retry.',
      );
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  bool _onAction(RemoteAction action) {
    if (action != RemoteAction.back) return false;
    if (_connecting) return true;
    if (_selectedNetwork != null) {
      _cancelJoin();
      return true;
    }
    final onBack = widget.onBack;
    if (onBack == null) return false;
    onBack();
    return true;
  }

  void _cancelJoin() {
    setState(() {
      _selectedNetwork = null;
      _password = '';
    });
    _refreshFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    double sx(double value) => value * size.width / 1920;
    double sy(double value) => value * size.height / 1080;

    return RemoteActionScope(
      onAction: _onAction,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Stack(
          children: [
            Positioned(top: sy(16), right: sx(16), child: const PowerButton()),
            Padding(
              padding: EdgeInsets.fromLTRB(sx(104), sy(74), sx(104), sy(64)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 9, child: _networkList(sx, sy)),
                  SizedBox(width: sx(72)),
                  Expanded(flex: 11, child: _rightPanel(sx, sy)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _networkList(double Function(double) sx, double Function(double) sy) {
    final error = _error ?? _statusError;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Connect to Wi-Fi',
          style: TextStyle(
            color: _ink,
            fontSize: sy(58),
            fontWeight: FontWeight.w800,
            letterSpacing: -1,
          ),
        ),
        SizedBox(height: sy(12)),
        Text(
          'Choose a network to get your Tomoro ready.',
          style: TextStyle(
            color: _ink.withValues(alpha: 0.55),
            fontSize: sy(23),
            fontWeight: FontWeight.w500,
          ),
        ),
        SizedBox(height: sy(38)),
        if (error != null)
          Text(
            error,
            style: TextStyle(color: Colors.red, fontSize: sy(20)),
          ),
        _secondaryButton(
          _scanning ? 'Scanning…' : 'Refresh networks',
          _scanning || _connecting || _checking ? null : _scan,
          sx,
          sy,
          autofocus: !_hasConnection,
          focusNode: _refreshFocus,
        ),
        SizedBox(height: sy(14)),
        Expanded(
          child: ListView(
            children: [
              if (!_scanning && error == null && _networks.isEmpty)
                Text(
                  _iface == null
                      ? 'No Wi-Fi adapter detected.'
                      : 'No networks found. Try refreshing.',
                ),
              for (final network in _networks) ...[
                _networkTile(network, sx, sy),
                SizedBox(height: sy(14)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _networkTile(
    WifiNetwork network,
    double Function(double) sx,
    double Function(double) sy,
  ) {
    final name = network.ssid;
    final connected = name == _connectedNetwork;
    return FocusableTap(
      borderRadius: BorderRadius.circular(sy(20)),
      onTap: _connecting || _scanning || connected || !network.supported
          ? null
          : () => _chooseNetwork(name, network.secured),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: sx(24), vertical: sy(20)),
        decoration: BoxDecoration(
          color: connected ? _lavenderDeep : _lavender,
          borderRadius: BorderRadius.circular(sy(20)),
          border: Border.all(color: _ink.withValues(alpha: 0.1)),
        ),
        child: Row(
          children: [
            Icon(
              network.signalDbm >= -60
                  ? Icons.wifi_rounded
                  : network.signalDbm >= -75
                  ? Icons.wifi_2_bar_rounded
                  : Icons.wifi_1_bar_rounded,
              size: sy(32),
              color: _ink,
            ),
            SizedBox(width: sx(18)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      color: _ink,
                      fontSize: sy(24),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (!network.supported)
                    Text(
                      'This network’s security is not supported by setup.',
                      style: TextStyle(
                        color: _ink.withValues(alpha: 0.55),
                        fontSize: sy(18),
                      ),
                    ),
                ],
              ),
            ),
            if (connected)
              Icon(
                Icons.check_circle_rounded,
                color: const Color(0xFF2E9E5B),
                size: sy(30),
              )
            else if (network.secured)
              Icon(
                Icons.lock_rounded,
                color: _ink.withValues(alpha: 0.42),
                size: sy(24),
              ),
          ],
        ),
      ),
    );
  }

  Widget _rightPanel(double Function(double) sx, double Function(double) sy) {
    if (_selectedNetwork != null) return _passwordPanel(sx, sy);
    final connected = _hasConnection;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: sy(112),
          height: sy(112),
          decoration: const BoxDecoration(
            color: _lavender,
            shape: BoxShape.circle,
          ),
          child: Icon(
            connected ? Icons.wifi_rounded : Icons.wifi_find_rounded,
            color: _ink,
            size: sy(56),
          ),
        ),
        SizedBox(height: sy(28)),
        Text(
          !_statusKnown
              ? (_statusError == null
                    ? 'Checking network…'
                    : 'Network status unavailable')
              : _connectedNetwork != null
              ? 'Connected to $_connectedNetwork'
              : _hasEthernet
              ? 'Connected via Ethernet'
              : connected
              ? 'Connected to Wi-Fi'
              : _wifi?.carrier == true
              ? 'Waiting for a network address…'
              : _iface == null
              ? 'No Wi-Fi adapter detected'
              : 'Select a Wi-Fi network',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _ink,
            fontSize: sy(32),
            fontWeight: FontWeight.w800,
          ),
        ),
        SizedBox(height: sy(12)),
        Text(
          connected
              ? 'You are ready to continue.'
              : _iface == null
              ? 'Connect an Ethernet cable or attach a Wi-Fi adapter.'
              : 'Available networks appear on the left.',
          style: TextStyle(
            color: _ink.withValues(alpha: 0.5),
            fontSize: sy(21),
          ),
        ),
        SizedBox(height: sy(54)),
        if (connected)
          _actionButton(
            _checking ? 'Checking…' : 'Continue',
            _checking || _scanning || _refreshing ? null : _continue,
            sx,
            sy,
            autofocus: true,
            focusNode: _continueFocus,
          ),
      ],
    );
  }

  Widget _passwordPanel(
    double Function(double) sx,
    double Function(double) sy,
  ) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _secured ? 'Enter password' : 'Join open network',
          style: TextStyle(
            color: _ink,
            fontSize: sy(36),
            fontWeight: FontWeight.w800,
          ),
        ),
        SizedBox(height: sy(6)),
        Text(
          _selectedNetwork!,
          style: TextStyle(
            color: _ink.withValues(alpha: 0.55),
            fontSize: sy(22),
          ),
        ),
        if (_secured) ...[
          SizedBox(height: sy(22)),
          Container(
            height: sy(68),
            padding: EdgeInsets.symmetric(horizontal: sx(24)),
            decoration: BoxDecoration(
              color: const Color(0xFFF4F4F6),
              borderRadius: BorderRadius.circular(sy(16)),
              border: Border.all(color: _ink.withValues(alpha: 0.18)),
            ),
            alignment: Alignment.centerLeft,
            child: Text(
              _password.isEmpty ? 'Wi-Fi password' : '•' * _password.length,
              style: TextStyle(
                color: _password.isEmpty ? _ink.withValues(alpha: 0.35) : _ink,
                fontSize: sy(25),
                letterSpacing: _password.isEmpty ? 0 : 4,
              ),
            ),
          ),
          SizedBox(height: sy(22)),
          OnScreenKeyboard(
            key: ValueKey(_selectedNetwork),
            firstKeyFocus: _joinFocus,
            enabled: !_connecting,
            onCharacter: (character) => setState(() => _password += character),
            onBackspace: () {
              if (_password.isNotEmpty) {
                setState(
                  () =>
                      _password = _password.substring(0, _password.length - 1),
                );
              }
            },
          ),
        ],
        SizedBox(height: sy(24)),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            _secondaryButton(
              'Cancel',
              _connecting ? null : _cancelJoin,
              sx,
              sy,
            ),
            SizedBox(width: sx(14)),
            _actionButton(
              _connecting ? 'Connecting…' : 'Connect',
              _connecting ||
                      _refreshing ||
                      _scanning ||
                      (_secured && _password.isEmpty)
                  ? null
                  : _connect,
              sx,
              sy,
              focusNode: _secured ? null : _joinFocus,
            ),
          ],
        ),
      ],
    );
  }

  Widget _actionButton(
    String label,
    VoidCallback? onTap,
    double Function(double) sx,
    double Function(double) sy, {
    FocusNode? focusNode,
    bool autofocus = false,
  }) {
    return FocusableTap(
      autofocus: autofocus,
      focusNode: focusNode,
      borderRadius: BorderRadius.circular(sy(30)),
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: sx(44), vertical: sy(17)),
        decoration: BoxDecoration(
          color: onTap == null ? _ink.withValues(alpha: 0.3) : _ink,
          borderRadius: BorderRadius.circular(sy(30)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: Colors.white,
            fontSize: sy(21),
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _secondaryButton(
    String label,
    VoidCallback? onTap,
    double Function(double) sx,
    double Function(double) sy, {
    FocusNode? focusNode,
    bool autofocus = false,
  }) {
    return FocusableTap(
      autofocus: autofocus,
      focusNode: focusNode,
      borderRadius: BorderRadius.circular(sy(30)),
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: sx(34), vertical: sy(16)),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(sy(30)),
          border: Border.all(color: _ink.withValues(alpha: 0.25)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: _ink,
            fontSize: sy(21),
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
