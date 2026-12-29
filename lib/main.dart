import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'firebase_options.dart';
import 'splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const NearZoopApp());
}

class NearZoopApp extends StatelessWidget {
  const NearZoopApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: 'NearZoop',
      debugShowCheckedModeBanner: false,
      home: SplashScreen(),
    );
  }
}
