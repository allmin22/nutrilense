import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'theme.dart';
import 'services/auth_service.dart';
import 'services/user_service.dart';
import 'services/report_service.dart'; // C단계에서 만듦
import 'services/functions_analyzer.dart'; // 실제 분석은 Cloud Functions (functions/)
import 'screens/onboarding/login_screen.dart';
import 'screens/onboarding/nickname_screen.dart';
import 'screens/main_shell.dart';

class NutrilenseApp extends StatelessWidget {
  const NutrilenseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider(create: (_) => AuthService()),
        Provider(create: (_) => UserService()),
        Provider(
          create: (_) => ReportService(FunctionsAnalyzer()),
        ),
      ],
      child: MaterialApp(
        title: 'Nutrilense',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const AuthGate(),
      ),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: context.read<AuthService>().authChanges(),
      builder: (context, authSnap) {
        if (authSnap.connectionState == ConnectionState.waiting) {
          return const Splash();
        }
        final user = authSnap.data;
        if (user == null) return const LoginScreen();
        if (user.isAnonymous) return const MainShell();
        return StreamBuilder(
          stream: context.read<UserService>().watch(user.uid),
          builder: (context, docSnap) {
            if (!docSnap.hasData) return const Splash();
            if (!docSnap.data!.exists) {
              return NicknameScreen(initial: user.displayName ?? '');
            }
            return const MainShell();
          },
        );
      },
    );
  }
}

class Splash extends StatelessWidget {
  const Splash({super.key});
  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}
