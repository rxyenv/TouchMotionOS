import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tomoro_launcher/gamepad_navigator.dart';
import 'package:tomoro_launcher/l10n/app_localizations.dart';
import 'package:tomoro_launcher/main.dart';
import 'package:tomoro_launcher/network_service.dart';
import 'package:tomoro_launcher/screens/wifi_onboarding_screen.dart';

class FakeNetworkService extends NetworkService {
  List<NetworkInterface> interfaces = [];
  List<WifiNetwork> networks = [];
  String? failure;
  String? joinedSsid;
  String? joinedPassword;
  String? scannedInterface;
  String? joinFailure;

  @override
  Future<List<NetworkInterface>> status() async {
    if (failure != null) throw NetworkException(failure!);
    return interfaces;
  }

  @override
  Future<List<WifiNetwork>> scan(String iface) async {
    scannedInterface = iface;
    return networks;
  }

  @override
  Future<void> connect(String iface, String ssid, String? password) async {
    joinedSsid = ssid;
    joinedPassword = password;
    if (joinFailure != null) throw NetworkException(joinFailure!);
  }
}

NetworkInterface wifi({bool carrier = false, bool address = false}) =>
    NetworkInterface(
      name: 'wlan0',
      kind: 'wifi',
      carrier: carrier,
      addresses: address ? ['192.168.1.5'] : [],
      ssid: carrier ? 'Real AP' : null,
    );

Future<void> showWifi(
  WidgetTester tester,
  FakeNetworkService service,
  VoidCallback onContinue,
) async {
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: WifiOnboardingScreen(
        networkService: service,
        onContinue: onContinue,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('secured join sends the entered password and displays failure', (
    tester,
  ) async {
    final service = FakeNetworkService()
      ..interfaces = [wifi()]
      ..networks = [
        const WifiNetwork(ssid: 'Real AP', secured: true, signalDbm: -45),
      ]
      ..joinFailure = 'Wrong password';
    await showWifi(tester, service, () {});
    await tester.tap(find.text('Real AP'));
    await tester.pump();
    for (final character in 'password'.split('')) {
      await tester.tap(find.text(character));
      await tester.pump();
    }
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    expect(service.joinedPassword, 'password');
    expect(find.text('Wrong password'), findsOneWidget);
    expect(find.text('Continue'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'controller opens a network, types, and backs out of the keyboard',
    (tester) async {
      final service = FakeNetworkService()
        ..interfaces = [wifi()]
        ..networks = [
          const WifiNetwork(ssid: 'Real AP', secured: true, signalDbm: -45),
        ];
      await showWifi(tester, service, () {});
      final controller = GamepadNavigator(GlobalKey<NavigatorState>());

      Future<void> press(RemoteAction action) async {
        controller.dispatch(action);
        await tester.pumpAndSettle();
      }

      await press(RemoteAction.down);
      await press(RemoteAction.select);
      expect(find.text('Enter password'), findsOneWidget);
      await press(RemoteAction.select);
      expect(find.text('•'), findsOneWidget);
      await press(RemoteAction.back);
      expect(find.text('Enter password'), findsNothing);
      expect(service.joinedSsid, isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'controller uses setup controls and advances one slide at a time',
    (tester) async {
      final service = FakeNetworkService()
        ..interfaces = [
          const NetworkInterface(
            name: 'eth0',
            kind: 'ethernet',
            carrier: true,
            addresses: ['192.168.1.2'],
          ),
        ];
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final key = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: key,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: OnboardingScreen(networkService: service),
        ),
      );
      await tester.pumpAndSettle();
      final controller = GamepadNavigator(key);
      double? page() =>
          tester.widget<PageView>(find.byType(PageView)).controller!.page;

      Future<void> press(RemoteAction action) async {
        controller.dispatch(action);
        await tester.pumpAndSettle();
      }

      await press(RemoteAction.down);
      await press(RemoteAction.down);
      await press(RemoteAction.select);
      expect(page(), 1);
      await press(RemoteAction.left);
      expect(page(), 1);

      await press(RemoteAction.right);
      await press(RemoteAction.select);
      expect(page(), 2);
      await press(RemoteAction.right);
      expect(page(), 3);
      await press(RemoteAction.select);
      expect(page(), 4);
      await press(RemoteAction.back);
      expect(page(), 3);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Ethernet permits continuing without a Wi-Fi adapter', (
    tester,
  ) async {
    final service = FakeNetworkService()
      ..interfaces = [
        const NetworkInterface(
          name: 'eth0',
          kind: 'ethernet',
          carrier: true,
          addresses: ['192.168.1.2'],
        ),
      ];
    var continued = false;
    await showWifi(tester, service, () => continued = true);
    expect(find.text('Connected via Ethernet'), findsOneWidget);
    expect(service.scannedInterface, isNull);
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(continued, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('association without DHCP does not allow continuing', (
    tester,
  ) async {
    final service = FakeNetworkService()..interfaces = [wifi(carrier: true)];
    await showWifi(tester, service, () {});
    expect(find.text('Waiting for a network address…'), findsOneWidget);
    expect(find.text('Continue'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('join waits for the requested SSID to receive an address', (
    tester,
  ) async {
    final service = FakeNetworkService()
      ..interfaces = [wifi()]
      ..networks = [
        const WifiNetwork(ssid: 'Real AP', secured: false, signalDbm: -45),
      ];
    await showWifi(tester, service, () {});
    expect(service.scannedInterface, 'wlan0');
    await tester.tap(find.text('Real AP'));
    await tester.pump();
    await tester.tap(find.text('Connect'));
    await tester.pump();
    expect(service.joinedSsid, 'Real AP');
    expect(service.joinedPassword, isNull);
    expect(find.text('Continue'), findsNothing);
    service.interfaces = [wifi(carrier: true, address: true)];
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('Connected to Real AP'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Continue rechecks a connection lost since the last poll', (
    tester,
  ) async {
    final service = FakeNetworkService()
      ..interfaces = [wifi(carrier: true, address: true)];
    var continued = false;
    await showWifi(tester, service, () => continued = true);
    service.interfaces = [wifi()];
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(continued, isFalse);
    expect(
      find.text('Connection lost. Connect to a network to continue.'),
      findsOneWidget,
    );
    expect(find.text('Continue'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('polling removes stale connection state', (tester) async {
    final service = FakeNetworkService()
      ..interfaces = [wifi(carrier: true, address: true)];
    await showWifi(tester, service, () {});
    service.interfaces = [wifi()];
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.text('Connected to Real AP'), findsNothing);
    expect(find.text('Continue'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('service failure is visible and never reports connected', (
    tester,
  ) async {
    final service = FakeNetworkService()..failure = 'Wi-Fi service unavailable';
    await showWifi(tester, service, () {});
    expect(find.text('Wi-Fi service unavailable'), findsOneWidget);
    expect(find.text('Network status unavailable'), findsOneWidget);
    expect(find.text('Continue'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
