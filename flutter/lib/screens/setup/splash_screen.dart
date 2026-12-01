import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/routing/app_router.dart';
import '../../providers/auth/auth_provider.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  Future<void> _init() async {
    final auth = context.read<AuthProvider>();
    if (auth.status == AuthStatus.uninitialized) {
      await auth.initialize();
    }

    if (!mounted) return;
    if (auth.hasVault) {
      Navigator.pushReplacementNamed(context, AppRoute.unlock.path);
    } else {
      Navigator.pushReplacementNamed(context, AppRoute.setup.path);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset('assets/icon.png', width: 80, height: 80),
            const SizedBox(height: 16),
            Text('Mithrad', style: AppTypography.textTheme.displayLarge),
            const SizedBox(height: 24),
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation(AppColors.copperSecurity),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
