import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'ui.dart';
import 'auth.dart';
import 'home.dart';

void main() => runApp(const TrackItApp());

class TrackItApp extends StatefulWidget {
  const TrackItApp({super.key});
  @override
  State<TrackItApp> createState() => _TrackItAppState();
}

class _TrackItAppState extends State<TrackItApp> {
  final api = TrackApi(
    Uri.parse(
      const String.fromEnvironment(
        'TRACKIT_URL',
        defaultValue: 'https://trackit-rho-one.vercel.app/',
      ),
    ),
  );
  bool? authenticated;
  String? joinToken, error;
  Key nav = UniqueKey();
  @override
  void initState() {
    super.initState();
    api.onExpired = () => session(false);
    restore();
  }

  Future<void> restore() async {
    try {
      final yes = await api.restore();
      if (mounted) session(yes);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  void session(bool active) {
    if (mounted) {
      setState(() {
        authenticated = active;
        nav = UniqueKey();
        error = null;
      });
    }
  }

  @override
  Widget build(BuildContext c) => MaterialApp(
    key: nav,
    debugShowCheckedModeBanner: false,
    title: 'TrackIt',
    theme: ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      scaffoldBackgroundColor: bg,
      colorScheme: const ColorScheme.dark(
        primary: accent,
        surface: surface,
        onSurface: ink,
        error: negative,
      ),
      appBarTheme: const AppBarTheme(backgroundColor: bg, foregroundColor: ink),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          side: const BorderSide(color: Colors.white12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: strong,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: fieldColor,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.white12),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: accent),
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    home: authenticated == null
        ? Scaffold(
            body: Center(
              child: error == null
                  ? const CircularProgressIndicator()
                  : TextButton(
                      onPressed: restore,
                      child: Text('$error · Retry'),
                    ),
            ),
          )
        : authenticated!
        ? HomePage(
            api: api,
            logout: () => session(false),
            initialJoin: joinToken,
            onJoinHandled: () => joinToken = null,
          )
        : AuthPage(
            api: api,
            authenticated: () => session(true),
            onInvite: (t) => joinToken = t,
          ),
  );
}
