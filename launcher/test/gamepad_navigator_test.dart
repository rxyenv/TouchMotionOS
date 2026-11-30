import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamepads/gamepads.dart';
import 'package:tomoro_launcher/gamepad_navigator.dart';

void main() {
  test('Xbox Linux button, hat and stick events map once per actuation', () {
    final normalizer = GamepadNormalizer.forPlatform(GamepadPlatform.linux);
    final actions = GamepadActions();

    List<RemoteAction> send(
      String key,
      double value, {
      KeyType type = KeyType.analog,
      String device = '/dev/input/js0',
    }) => normalizer
        .normalize(
          GamepadEvent(
            gamepadId: device,
            timestamp: 0,
            type: type,
            key: key,
            value: value,
            vendorId: 0x045e,
            productId: 0x028e,
          ),
        )
        .map(actions.accept)
        .nonNulls
        .toList();

    expect(send('0', 1, type: KeyType.button), [RemoteAction.select]);
    expect(send('0', 1, type: KeyType.button), isEmpty);
    expect(send('0', 0, type: KeyType.button), isEmpty);
    expect(send('0', 1, type: KeyType.button), [RemoteAction.select]);
    expect(send('1', 1, type: KeyType.button), [RemoteAction.back]);
    expect(send('7', -32767), [RemoteAction.up]);
    expect(send('6', 32767), [RemoteAction.right]);
    expect(send('7', 32767), [RemoteAction.down]);
    expect(send('1', -32767), [RemoteAction.up]);
    expect(send('1', -15000), isEmpty);
    expect(send('1', -32767), isEmpty);
    expect(send('1', -32767, device: '/dev/input/js1'), [RemoteAction.up]);
    actions.disconnect('/dev/input/js0');
    expect(send('1', -32767), [RemoteAction.up]);
    expect(send('1', 0), isEmpty);
    expect(send('1', -32767), [RemoteAction.up]);
  });

  testWidgets('move and activate focus, then back dismisses only the dialog', (
    tester,
  ) async {
    final key = GlobalKey<NavigatorState>();
    final controller = GamepadNavigator(key);
    var pageBacks = 0;

    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: key,
        home: RemoteActionScope(
          onAction: (action) {
            if (action != RemoteAction.back) return false;
            pageBacks++;
            return true;
          },
          child: Scaffold(
            body: Builder(
              builder: (context) => Row(
                children: [
                  TextButton(
                    autofocus: true,
                    onPressed: () {},
                    child: const Text('First'),
                  ),
                  TextButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (context) =>
                          const AlertDialog(content: Text('Controller dialog')),
                    ),
                    child: const Text('Open'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    controller.dispatch(RemoteAction.right);
    await tester.pump();
    controller.dispatch(RemoteAction.select);
    await tester.pumpAndSettle();
    expect(find.text('Controller dialog'), findsOneWidget);

    controller.dispatch(RemoteAction.back);
    await tester.pumpAndSettle();
    expect(find.text('Controller dialog'), findsNothing);
    expect(pageBacks, 0);

    controller.dispatch(RemoteAction.back);
    expect(pageBacks, 1);
  });
}
