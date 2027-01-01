import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'app_error_screen.dart';
import 'data_service.dart';
import 'firebase_options.dart';
import 'notifications_screen.dart';
import 'splash_screen.dart';
import 'src/analytics.dart';
import 'src/code_push.dart';
import 'src/push_service.dart';
import 'widgets/app_motion.dart';

/// Root navigator — push taps (and foreground snacks) act through
/// it from outside the widget tree.
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  bool firebaseReady = true;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (_) {
    firebaseReady = false;
  }
  // Product analytics (guarded; no-op without Firebase support),
  // like the web's firebase.ts isSupported() check.
  unawaited(Analytics.instance.init());
  // Push: foreground snack + tap deep-links (inbox). Token
  // registration happens on sign-in (Home listens to identity).
  unawaited(
    PushService.instance.init(
      navigatorKey: rootNavigatorKey,
      onNotificationTap: () async {
        final NavigatorState? nav = rootNavigatorKey.currentState;
        if (nav == null) return;
        NearZoopDataService? service;
        try {
          service = NearZoopDataService();
        } catch (_) {
          service = null;
        }
        await nav.push<void>(
          MaterialPageRoute<void>(
            builder: (_) => NotificationsScreen(
              offers: const [],
              fix: const LatLng(0, 0),
              dataService: service,
              signedInPhone: service?.signedInPhone,
            ),
          ),
        );
      },
    ),
  );
  // Background code-push check (never blocks startup; no-op unless
  // this build was produced by Shorebird — see shorebird.yaml).
  initCodePush();

  final FlutterErrorDetails? initialError = _lastFlutterError;
  if (initialError != null) {
    runApp(_ErrorApp(errorRef: _errorRef(initialError), onRetry: () => main()));
    return;
  }

  if (!firebaseReady) {
    // Firebase couldn't start (config/network): the Back soon
    // screen instead of a crash.
    runApp(_BackSoonApp(onRetry: () => main()));
    return;
  }

  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.dumpErrorToConsole(details);
    _lastFlutterError = details;
    final String ref = _errorRef(details);
    runApp(_ErrorApp(errorRef: ref, onRetry: () => main()));
  };
  runApp(const NearZoopApp());
}

FlutterErrorDetails? _lastFlutterError;

String _errorRef(FlutterErrorDetails details) {
  final String text = details.toString();
  int hash = 0;
  for (int i = 0; i < text.length; i++) {
    hash = (hash * 31 + text.codeUnitAt(i)) & 0x7fffffff;
  }
  return 'E-503-${hash.toString().padLeft(4, '0').substring(0, 4)}';
}

class _ErrorApp extends StatelessWidget {
  const _ErrorApp({required this.errorRef, required this.onRetry});

  final String errorRef;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NearZoop',
      debugShowCheckedModeBanner: false,
      home: AppErrorScreen(errorRef: errorRef, onRetry: onRetry),
    );
  }
}

class _BackSoonApp extends StatelessWidget {
  const _BackSoonApp({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NearZoop',
      debugShowCheckedModeBanner: false,
      home: BackSoonScreen(onRetry: onRetry),
    );
  }
}

class NearZoopApp extends StatelessWidget {
  const NearZoopApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NearZoop',
      debugShowCheckedModeBanner: false,
      // One slide+fade transition for every screen change, app-wide.
      theme: ThemeData(
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: <TargetPlatform, PageTransitionsBuilder>{
            TargetPlatform.android: NearZoopPageTransitionsBuilder(),
            TargetPlatform.iOS: NearZoopPageTransitionsBuilder(),
            TargetPlatform.macOS: NearZoopPageTransitionsBuilder(),
            TargetPlatform.linux: NearZoopPageTransitionsBuilder(),
            TargetPlatform.windows: NearZoopPageTransitionsBuilder(),
            TargetPlatform.fuchsia: NearZoopPageTransitionsBuilder(),
          },
        ),
      ),
      navigatorKey: rootNavigatorKey,
      home: const SplashScreen(),
    );
  }
}
