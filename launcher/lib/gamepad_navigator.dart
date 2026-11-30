import 'dart:async';

import 'package:flutter/material.dart';
import 'package:gamepads/gamepads.dart';

enum RemoteAction { up, down, left, right, select, back }

class _RemoteIntent extends Intent {
  const _RemoteIntent(this.action);

  final RemoteAction action;
}

/// Handles page-specific input in the currently focused part of the route.
class RemoteActionScope extends StatelessWidget {
  const RemoteActionScope({
    super.key,
    required this.onAction,
    required this.child,
  });

  final bool Function(RemoteAction) onAction;
  final Widget child;

  @override
  Widget build(BuildContext context) => Actions(
    actions: {
      _RemoteIntent: CallbackAction<_RemoteIntent>(
        onInvoke: (intent) => onAction(intent.action),
      ),
    },
    child: child,
  );
}

/// Converts normalized controller input into one action per button press or
/// stick movement. The deadzone re-arms the stick independently for each pad.
class GamepadActions {
  final _held = <String, Map<Object, RemoteAction>>{};

  void disconnect(String id) => _held.remove(id);

  RemoteAction? accept(NormalizedGamepadEvent event) {
    final input = event.button ?? event.axis!;
    final held = _held.putIfAbsent(event.gamepadId, () => {});
    final previous = held[input];
    final value = event.value;
    final action = switch (input) {
      GamepadButton.a when value > 0.5 => RemoteAction.select,
      GamepadButton.b when value > 0.5 => RemoteAction.back,
      GamepadButton.dpadUp when value > 0.5 => RemoteAction.up,
      GamepadButton.dpadDown when value > 0.5 => RemoteAction.down,
      GamepadButton.dpadLeft when value > 0.5 => RemoteAction.left,
      GamepadButton.dpadRight when value > 0.5 => RemoteAction.right,
      GamepadAxis.leftStickX when value >= 0.55 => RemoteAction.right,
      GamepadAxis.leftStickX when value <= -0.55 => RemoteAction.left,
      GamepadAxis.leftStickY when value >= 0.55 => RemoteAction.up,
      GamepadAxis.leftStickY when value <= -0.55 => RemoteAction.down,
      GamepadAxis.leftStickX ||
      GamepadAxis.leftStickY when value.abs() > 0.3 => previous,
      _ => null,
    };

    if (action == null) {
      held.remove(input);
    } else {
      held[input] = action;
    }
    return action == previous ? null : action;
  }
}

/// Applies controller actions to the same Flutter focus targets as the
/// launcher widgets. Back dismisses the active dialog or route.
class GamepadNavigator {
  GamepadNavigator(this._navigatorKey);

  final GlobalKey<NavigatorState> _navigatorKey;
  final _actions = GamepadActions();

  static void start(GlobalKey<NavigatorState> navigatorKey) {
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    final navigator = GamepadNavigator(navigatorKey);
    Gamepads.normalizedEvents.listen(
      navigator._onEvent,
      onError: (Object _) {},
    );
    Gamepads.onDisconnected.listen((event) {
      navigator._actions.disconnect(event.gamepadId);
      Gamepads.normalizer?.removeDevice(event.gamepadId);
    });
  }

  void _onEvent(NormalizedGamepadEvent event) {
    final action = _actions.accept(event);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (action != null &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed)) {
      dispatch(action);
    }
  }

  void dispatch(RemoteAction action) {
    final focus = FocusManager.instance.primaryFocus;
    final context = focus?.context;
    if (context != null &&
        Actions.maybeInvoke(context, _RemoteIntent(action)) == true) {
      return;
    }
    if (action == RemoteAction.back) {
      final navigator = _navigatorKey.currentState;
      if (navigator != null) unawaited(navigator.maybePop());
      return;
    }
    if (focus == null) return;

    if (focus is FocusScopeNode) {
      focus.nextFocus();
      return;
    }
    if (action == RemoteAction.select) {
      if (context != null) Actions.maybeInvoke(context, const ActivateIntent());
      return;
    }
    final direction = switch (action) {
      RemoteAction.up => TraversalDirection.up,
      RemoteAction.down => TraversalDirection.down,
      RemoteAction.left => TraversalDirection.left,
      RemoteAction.right => TraversalDirection.right,
      _ => throw StateError('Expected a direction'),
    };
    focus.focusInDirection(direction);
  }
}
