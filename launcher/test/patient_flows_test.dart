import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tomoro_launcher/gamepad_navigator.dart';
import 'package:tomoro_launcher/l10n/app_localizations.dart';
import 'package:tomoro_launcher/patient_service.dart';
import 'package:tomoro_launcher/physio_service.dart';
import 'package:tomoro_launcher/screens/organisation_screen.dart';
import 'package:tomoro_launcher/screens/patient_profile_screen.dart';
import 'package:tomoro_launcher/screens/physio_screen.dart';
import 'package:tomoro_launcher/session.dart';

class FakePatients implements PatientService {
  final result = Completer<Patient?>();
  final calls = <String>[];
  @override
  Future<List<Patient>> listPatients() async => const [
    Patient(id: 'a', name: 'Patient A'),
    Patient(id: 'b', name: 'Patient B'),
  ];
  @override
  Future<Patient?> authenticate(String patientId, String pin) {
    calls.add('$patientId:$pin');
    return result.future;
  }
}

class FakePhysio extends PhysioService {
  final result = Completer<void>();
  int calls = 0;
  @override
  Future<void> submit(String patientName, PhysioRequestType type) {
    calls++;
    return result.future;
  }
}

Future<void> show(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: screen,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() {
    Session.patientName = null;
    Session.patientId = null;
  });

  testWidgets('controller selects a patient and enters the PIN', (
    tester,
  ) async {
    final service = FakePatients();
    await show(tester, OrganisationScreen(service: service));
    final controller = GamepadNavigator(GlobalKey<NavigatorState>());

    Future<void> press(RemoteAction action) async {
      controller.dispatch(action);
      await tester.pumpAndSettle();
    }

    await press(RemoteAction.select);
    expect(find.text('Patient B'), findsOneWidget);
    await press(RemoteAction.down);
    await press(RemoteAction.select);
    await press(RemoteAction.down);
    for (var i = 0; i < 4; ++i) {
      controller.dispatch(RemoteAction.select);
      await tester.pump();
    }
    expect(service.calls, hasLength(1));
    expect(service.calls.single, startsWith('b:'));
    service.result.complete(null);
    await tester.pumpAndSettle();
  });

  testWidgets('unconfigured login shows retry without demo patients', (
    tester,
  ) async {
    await show(tester, const OrganisationScreen());
    expect(
      find.text('Patient sign-in is unavailable. Please try again later.'),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Aman Kumar M'), findsNothing);
  });

  testWidgets(
    'PIN is masked, cleared on patient change, and 0000 goes to service',
    (tester) async {
      final service = FakePatients();
      await show(tester, OrganisationScreen(service: service));
      Future<void> select(String name) async {
        await tester.tap(find.byType(DropdownButton<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text(name).last);
        await tester.pumpAndSettle();
      }

      await select('Patient A');
      await tester.tap(find.text('1'));
      await tester.pump();
      expect(find.text('•'), findsOneWidget);
      await select('Patient B');
      expect(find.text('•'), findsNothing);
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.text('0'));
        await tester.pump();
      }
      expect(service.calls, ['b:0000']);
      expect(Session.patientName, isNull);
      service.result.complete(null);
      await tester.pumpAndSettle();
      expect(find.text("That code didn't match. Try again."), findsOneWidget);
    },
  );

  testWidgets('successful service authentication sets patient identity', (
    tester,
  ) async {
    final service = FakePatients();
    await show(tester, OrganisationScreen(service: service));
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Patient A').last);
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('2'));
      await tester.pump();
    }
    service.result.complete(const Patient(id: 'a', name: 'Patient A'));
    await tester.pumpAndSettle();
    expect(find.byType(PatientProfileScreen), findsOneWidget);
    expect(Session.patientId, 'a');
    expect(Session.patientName, 'Patient A');
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(Session.patientId, isNull);
  });

  testWidgets('service failure leaves login available for another attempt', (
    tester,
  ) async {
    final service = FakePatients();
    await show(tester, OrganisationScreen(service: service));
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Patient A').last);
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('2'));
      await tester.pump();
    }
    service.result.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(
      find.text('Could not complete sign-in. Please try again.'),
      findsOneWidget,
    );
    expect(find.text('0'), findsOneWidget);
    expect(Session.patientName, isNull);
  });

  testWidgets('profile has no sample prescriptions or completed days', (
    tester,
  ) async {
    await show(tester, const PatientProfileScreen());
    expect(find.text('Weekly progress is not available yet.'), findsOneWidget);
    expect(
      find.text('Your prescribed routine is not available yet.'),
      findsOneWidget,
    );
    expect(
      find.text('Your recommendations are not available yet.'),
      findsOneWidget,
    );
    expect(find.text('Sky Hopper'), findsNothing);
    expect(find.byIcon(Icons.check), findsNothing);
  });

  testWidgets('physio submits once while pending and after receipt', (
    tester,
  ) async {
    Session.patientName = 'Patient A';
    final service = FakePhysio();
    await show(tester, PhysioScreen(service: service));
    await tester.tap(find.text('Consult now'));
    await tester.pump();
    await tester.tap(find.text('Consult now'));
    await tester.pump();
    expect(service.calls, 1);
    service.result.complete();
    await tester.pumpAndSettle();
    final submitted = find.text(
      'Consultation request submitted. Awaiting confirmation.',
    );
    expect(submitted, findsWidgets);
    await tester.tap(submitted.first);
    await tester.pump();
    expect(service.calls, 1);
  });
}
