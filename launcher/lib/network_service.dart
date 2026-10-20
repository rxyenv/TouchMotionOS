import 'dart:async';
import 'dart:convert';
import 'dart:io';

class NetworkInterface {
  const NetworkInterface({
    required this.name,
    required this.kind,
    required this.carrier,
    required this.addresses,
    this.ssid,
  });

  factory NetworkInterface.fromJson(Map<String, dynamic> json) =>
      NetworkInterface(
        name: json['name'] as String,
        kind: json['kind'] as String,
        carrier: json['carrier'] == true,
        addresses: (json['ipv4'] as List<dynamic>? ?? []).cast<String>(),
        ssid: json['ssid'] as String?,
      );

  final String name;
  final String kind;
  final bool carrier;
  final List<String> addresses;
  final String? ssid;

  // A radio association alone does not mean DHCP has supplied an address.
  bool get connected => carrier && addresses.isNotEmpty;
  bool get isWifi => kind == 'wifi';
}

class WifiNetwork {
  const WifiNetwork({
    required this.ssid,
    required this.secured,
    required this.signalDbm,
    this.supported = true,
  });

  factory WifiNetwork.fromJson(Map<String, dynamic> json) => WifiNetwork(
    ssid: json['ssid'] as String,
    secured: json['secured'] == true,
    signalDbm: json['signal_dbm'] as int,
    supported: json['supported'] != false,
  );

  final String ssid;
  final bool secured;
  final int signalDbm;
  final bool supported;
}

/// The appliance's wpa_supplicant-backed CLI. No simulated networks or joins.
class NetworkService {
  const NetworkService();

  Future<Map<String, dynamic>> _run(List<String> args) async {
    Process? process;
    try {
      process = await Process.start('tomoro-net', args);
      final stdout = utf8.decoder.bind(process.stdout).join();
      final stderr = utf8.decoder.bind(process.stderr).join();
      final result = await Future.wait<Object>([
        process.exitCode,
        stdout,
        stderr,
      ]).timeout(const Duration(seconds: 35));
      final data = jsonDecode(result[1] as String) as Map<String, dynamic>;
      if (result[0] != 0 || data['error'] != null) {
        throw NetworkException(
          data['error'] as String? ?? 'Wi-Fi service failed. Try again.',
        );
      }
      return data;
    } on TimeoutException {
      process?.kill();
      throw const NetworkException('Wi-Fi request timed out. Try again.');
    } on ProcessException {
      throw const NetworkException('Wi-Fi service is unavailable on this device.');
    } on FormatException {
      throw const NetworkException('Wi-Fi service returned an invalid response.');
    }
  }

  Future<List<NetworkInterface>> status() async {
    final data = await _run(['status']);
    return (data['interfaces'] as List<dynamic>)
        .map((item) => NetworkInterface.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<List<WifiNetwork>> scan(String iface) async {
    final data = await _run(['scan', iface]);
    return (data['networks'] as List<dynamic>)
        .map((item) => WifiNetwork.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<void> connect(String iface, String ssid, String? password) async {
    await _run(['connect', iface, ssid, if (password != null) password]);
  }
}

class NetworkException implements Exception {
  const NetworkException(this.message);
  final String message;

  @override
  String toString() => message;
}
