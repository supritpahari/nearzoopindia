import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'firebase_options.dart';
import 'splash_screen.dart';
import 'src/code_push.dart';
import 'widgets/app_motion.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Background code-push check (never blocks startup; no-op unless
  // this build was produced by Shorebird — see shorebird.yaml).
  initCodePush();
  runApp(const NearZoopApp());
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
      home: const SplashScreen(),
    );
  }
}
