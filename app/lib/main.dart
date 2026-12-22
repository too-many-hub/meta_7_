import "dart:async";

import "package:flutter/material.dart";
import "package:supabase_flutter/supabase_flutter.dart";

import "config.dart";
import "screens/home_screen.dart";
import "screens/login_screen.dart";
import "theme.dart";

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!AppConfig.isConfigured) {
    runApp(const _MissingConfigApp());
    return;
  }
  await AppThemes.loadSaved();
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    anonKey: AppConfig.supabaseAnonKey,
  );
  runApp(const Meta7App());
}

class Meta7App extends StatelessWidget {
  const Meta7App({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([AppThemes.notifier, AppThemes.nightNotifier]),
      builder: (context, _) {
        return MaterialApp(
          title: AppConfig.appName,
          debugShowCheckedModeBanner: false,
          theme: AppThemes.themeData(),
          home: const AuthGate(),
        );
      },
    );
  }
}

// Kirgan foydalanuvchi bo'lmasa - kirish sahifasi, bo'lsa - bosh ekran.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  Session? _session;
  StreamSubscription<AuthState>? _sub;

  @override
  void initState() {
    super.initState();
    final auth = Supabase.instance.client.auth;
    _session = auth.currentSession;
    _sub = auth.onAuthStateChange.listen((data) {
      if (!mounted) return;
      setState(() => _session = data.session);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    if (session == null) {
      return const LoginScreen();
    }
    return HomeScreen(key: ValueKey(session.user.id));
  }
}

class _MissingConfigApp extends StatelessWidget {
  const _MissingConfigApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppThemes.light(),
      home: const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              "Sozlamalar yo'q.\n\n"
              "app\\.env faylini to'ldirib, ilovani app\\run.ps1 orqali ishga tushiring.\n"
              "Yoki flutter run buyrug'iga --dart-define=SUPABASE_URL=... "
              "--dart-define=SUPABASE_ANON_KEY=... qo'shing.",
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
