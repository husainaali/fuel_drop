import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'firebase_options.dart';
import 'router.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (!kIsWeb) {
    // Drivers work offline: writes queue on the device and sync later.
    FirebaseDatabase.instance.setPersistenceEnabled(true);
    FirebaseDatabase.instance.setPersistenceCacheSizeBytes(20 * 1024 * 1024);
  }
  runApp(const ProviderScope(child: FuelDropApp()));
}

class FuelDropApp extends ConsumerStatefulWidget {
  const FuelDropApp({super.key});

  @override
  ConsumerState<FuelDropApp> createState() => _FuelDropAppState();
}

class _FuelDropAppState extends ConsumerState<FuelDropApp> {
  late final AppRouterDelegate router;

  @override
  void initState() {
    super.initState();
    router = AppRouterDelegate(ref);
  }

  @override
  void dispose() {
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
        title: 'Fuel Drop',
        debugShowCheckedModeBanner: false,
        theme: FD.light(),
        routerDelegate: router,
      );
}
