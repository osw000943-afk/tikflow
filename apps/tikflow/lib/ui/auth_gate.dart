import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../auth/session_manager.dart';
import '../core/theme.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'widgets/tikflow_logo.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool _bootstrapped = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _bootstrapped) return;
      _bootstrapped = true;
      context.read<SessionManager>().bootstrap();
    });
  }

  @override
  Widget build(BuildContext context) {
    final status = context.watch<SessionManager>().status;
    switch (status) {
      case AuthStatus.unknown:
        return const _SplashScreen();
      case AuthStatus.unauthenticated:
        return const LoginScreen();
      case AuthStatus.authenticated:
        return const HomeScreen();
    }
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.topCenter,
            radius: 1.2,
            colors: [Color(0xFF13233A), TikFlowColors.background],
          ),
        ),
        child: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TikFlowLogo(size: 88, showWordmark: true),
              SizedBox(height: 36),
              SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: TikFlowColors.primary,
                ),
              ),
              SizedBox(height: 16),
              Text(
                'Đang khôi phục phiên đăng nhập…',
                style: TextStyle(
                  color: TikFlowColors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
