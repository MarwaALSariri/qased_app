import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:qased_app/splash.dart';
import 'package:qased_app/ui/qased_theme.dart';

/// Errors are printed with `print`, not `dart:developer` log, because only
/// `print` reaches `adb logcat` / `flutter logs` in a RELEASE build.
void _report(String where, Object error, StackTrace? stack) {
  // ignore: avoid_print
  print('[FATAL] $where: $error\n${stack ?? ''}');
}

void main() {
  runZonedGuarded(() {
    // Inside the zone, so the binding and runApp share one zone.
    WidgetsFlutterBinding.ensureInitialized();

    // 1) Flutter framework errors (build / layout / paint)
    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      _report('Flutter', details.exception, details.stack);
    };

    // 2) Uncaught async errors from the engine
    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      _report('PlatformDispatcher', error, stack);
      return true; // handled — keep the app running
    };

    // 3) Isolate-level errors
    Isolate.current.addErrorListener(RawReceivePort((dynamic pair) {
      final err = pair as List<dynamic>;
      _report('Isolate', err.first as Object, StackTrace.fromString('${err.last}'));
    }).sendPort);

    // Fonts must be bundled in assets (no download at runtime).
    GoogleFonts.config.allowRuntimeFetching = false;

    runApp(const MyApp());
  }, (Object error, StackTrace stack) {
    // 4) Anything not handled above
    _report('Zone', error, stack);
  });
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Seer',
      theme: seerTheme(),
      // The whole app is Arabic-first, so RTL is set once here instead of
      // every screen wrapping itself in Directionality.
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const Splash(),
    );
  }
}
