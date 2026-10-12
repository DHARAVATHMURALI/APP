// lib/screens/splash_screen.dart
//
// Shows the Suraksha Voice branding for ~2s, then:
//   - If user is authenticated (JWT in prefs) → /feed
//   - If not authenticated → /login

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../services/tracking_service.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fade;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fade  = CurvedAnimation(parent: _controller, curve: Curves.easeIn);
    _scale = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
    );
    _controller.forward();

    // Delay to let providers (especially AuthProvider) finish loading from prefs
    Future.delayed(const Duration(milliseconds: 2200), () {
      if (!mounted) return;
      _checkForUpdateThenNavigate();
    });
  }

  Future<void> _checkForUpdateThenNavigate() async {
    final result = await UpdateService.instance.checkForUpdate();
    if (!mounted) return;

    if (result.urgency == UpdateUrgency.none) {
      _navigateNext();
      return;
    }

    final forced = result.urgency == UpdateUrgency.force;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: AlertDialog(
          backgroundColor: AppColors.cardBackground,
          title: Text(
            forced ? 'Update Required' : 'Update Available',
            style: const TextStyle(color: AppColors.textPrimary),
          ),
          content: Text(
            result.message ??
                (forced
                    ? 'A new version of the app is required to continue.'
                    : 'A new version of the app is available.'),
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          actions: [
            if (!forced)
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Later'),
              ),
            ElevatedButton(
              onPressed: () => UpdateService.instance.openPlayStore(),
              child: const Text('Update Now'),
            ),
          ],
        ),
      ),
    );

    if (!mounted) return;
    if (!forced) {
      _navigateNext();
    }
  }

  void _navigateNext() {
    final auth = context.read<AuthProvider>();

    if (auth.state == AuthState.initial) {
      // Still loading from SharedPreferences — wait a bit more
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted) _navigateNext();
      });
      return;
    }

    if (auth.isLoggedIn) {
      // Resume 1-minute tracking for the restored session
      final phone = auth.user?.mobile ?? '';
      if (phone.isNotEmpty) {
        TrackingService.instance.startTracking(phone);
      }
      Navigator.pushReplacementNamed(context, '/feed');
    } else {
      Navigator.pushReplacementNamed(context, '/login');
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      body: FadeTransition(
        opacity: _fade,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Logo
              ScaleTransition(
                scale: _scale,
                child: Container(
                  width: 110,
                  height: 110,
                  decoration: BoxDecoration(
                    color: AppColors.railBlueDark,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.railBlue.withValues(alpha: 0.4),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.campaign,
                    size: 64,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 32),

              // App name
              const Text(
                'SurakshaAI Voice',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 36,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 6),

              // Tagline
              const Text(
                'Railway PA Announcement System',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(height: 70),

              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AppColors.railBlue,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
