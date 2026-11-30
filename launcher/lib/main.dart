import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'gamepad_navigator.dart';
import 'l10n/app_localizations.dart';
import 'network_service.dart';
import 'onboarding_state.dart';
import 'remote_gate.dart';
import 'screens/settings_screen.dart';
import 'screens/language_screen.dart';
import 'screens/wifi_onboarding_screen.dart';
import 'session.dart';
import 'widgets/power_button.dart';
import 'screens/slide1.dart';
import 'screens/slide2.dart';
import 'screens/slide3.dart';
import 'screens/slide4.dart';
import 'screens/slide5.dart';
import 'screens/slide6.dart';
import 'screens/slide7.dart';
import 'screens/slide8.dart';
import 'screens/slide9.dart';
import 'screens/slide10.dart';
import 'screens/slide11.dart';
import 'screens/slide12.dart';
import 'screens/slide13.dart';
import 'screens/slide14.dart';
import 'screens/slide15.dart';
import 'screens/slide16.dart';

/// Root navigator handle: GamepadNavigator pops routes through it.
final navigatorKey = GlobalKey<NavigatorState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // This launcher is controller-only. Gamepad input comes through the native
  // plugin, while every physical-keyboard event is consumed here.
  HardwareKeyboard.instance.addHandler((_) => true);
  GamepadNavigator.start(navigatorKey);
  runApp(const MyApp());
}

/// Fade + gentle horizontal slide for every route push/pop. The incoming
/// page drifts in from the right while the outgoing one recedes slightly,
/// so forward and back both read as one fluid motion on the kiosk.
class _FadeSlideTransitionsBuilder extends PageTransitionsBuilder {
  const _FadeSlideTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final secondaryCurved = CurvedAnimation(
      parent: secondaryAnimation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return SlideTransition(
      // Recede left as the next page covers this one.
      position: Tween<Offset>(
        begin: Offset.zero,
        end: const Offset(-0.06, 0),
      ).animate(secondaryCurved),
      child: FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.06, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      ),
    );
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  /// Bundled Noto Sans with per-script fallbacks so every supported
  /// language renders from known font files instead of whatever fontconfig
  /// resolves on the device.
  static const _fontFallback = <String>[
    'NotoSansDevanagari',
    'NotoSansTamil',
    'NotoSansTelugu',
    'NotoSansMalayalam',
    'NotoSansKannada',
  ];

  static ThemeData _theme() {
    final base = ThemeData(
      useMaterial3: true,
      fontFamily: 'NotoSans',
      focusColor: const Color(0x667C3AED),
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(fontFamilyFallback: _fontFallback),
      primaryTextTheme: base.primaryTextTheme.apply(
        fontFamilyFallback: _fontFallback,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {TargetPlatform.linux: _FadeSlideTransitionsBuilder()},
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Locale>(
      valueListenable: Session.locale,
      builder: (context, locale, _) => MaterialApp(
        navigatorKey: navigatorKey,
        debugShowCheckedModeBanner: false,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: _theme(),
        home: const _StartupGate(),
      ),
    );
  }
}

class _StartupGate extends StatefulWidget {
  const _StartupGate();
  @override
  State<_StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<_StartupGate> {
  bool _setupComplete = OnboardingState.initialSetupDone;
  @override
  Widget build(BuildContext context) {
    if (!_setupComplete) {
      return SettingsScreen(
        initialSetup: true,
        onSetupComplete: () {
          OnboardingState.markInitialSetupDone();
          setState(() => _setupComplete = true);
        },
      );
    }
    return const RemoteGate(onboarding: OnboardingScreen());
  }
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    this.networkService = const NetworkService(),
  });

  final NetworkService networkService;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _pageCount = 18;

  final _controller = PageController();
  int _page = 0;
  bool _changingPage = false;

  Future<void> _goTo(int page) async {
    if (_changingPage ||
        !_controller.hasClients ||
        page < 0 ||
        page >= _pageCount) {
      return;
    }
    _changingPage = true;
    try {
      await _controller.animateToPage(
        page,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } finally {
      _changingPage = false;
    }
  }

  bool _onAction(RemoteAction action) {
    if (action == RemoteAction.back && _page > 0) {
      _goTo(_page - 1);
      return true;
    }
    if (_page < 2 || _page == _pageCount - 1) return false;
    switch (action) {
      case RemoteAction.left:
        _goTo(_page - 1);
        return true;
      case RemoteAction.right:
        _goTo(_page + 1);
        return true;
      default:
        return false;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RemoteActionScope(
      onAction: _onAction,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Stack(
          children: [
            PageView(
              controller: _controller,
              physics: const NeverScrollableScrollPhysics(),
              onPageChanged: (page) => setState(() => _page = page),
              children:
                  [
                        LanguageScreen(onContinue: () => _goTo(1)),
                        WifiOnboardingScreen(
                          networkService: widget.networkService,
                          onContinue: () => _goTo(2),
                          onBack: () => _goTo(0),
                        ),
                        const Slide1Screen(),
                        const Slide2Screen(),
                        const Slide3Screen(),
                        const Slide4Screen(),
                        const Slide5Screen(),
                        const Slide6Screen(),
                        const Slide7Screen(),
                        const Slide8Screen(),
                        const Slide9Screen(),
                        const Slide10Screen(),
                        const Slide11Screen(),
                        const Slide12Screen(),
                        const Slide13Screen(),
                        const Slide14Screen(),
                        const Slide15Screen(),
                        const Slide16Screen(),
                      ].indexed
                      .map(
                        (entry) => ExcludeFocus(
                          excluding: entry.$1 != _page,
                          child: entry.$2,
                        ),
                      )
                      .toList(),
            ),

            if (_page >= 2)
              const Positioned(top: 16, right: 16, child: PowerButton()),

            // Back arrow
            if (_page > 0)
              Positioned(
                left: 8,
                top: 0,
                bottom: 0,
                child: Center(
                  child: IconButton(
                    icon: const Icon(Icons.chevron_left, size: 36),
                    tooltip: 'Previous page',
                    onPressed: () => _goTo(_page - 1),
                  ),
                ),
              ),

            // Next arrow
            // Setup pages advance through their own validated Continue actions.
            if (_page >= 2 && _page < _pageCount - 1)
              Positioned(
                right: 8,
                top: 0,
                bottom: 0,
                child: Center(
                  child: IconButton(
                    icon: const Icon(Icons.chevron_right, size: 36),
                    autofocus: true,
                    tooltip: 'Next page',
                    onPressed: () => _goTo(_page + 1),
                  ),
                ),
              ),

            // Page dots
            Positioned(
              bottom: 16,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_pageCount, (i) {
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _page ? 10 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == _page
                          ? Colors.black
                          : Colors.black.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  );
                }),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
