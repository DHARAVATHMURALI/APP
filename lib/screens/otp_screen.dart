// lib/screens/otp_screen.dart
//
// Step 2 of login: user enters the 6-digit OTP received on WhatsApp.
// Expects route arguments: { phoneNumber, latitude, longitude, platform }

import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/settings_provider.dart';
import '../services/api_service.dart';
import '../services/tracking_service.dart';
import '../theme/app_theme.dart';
// import '../widgets/whatsapp_icon.dart'; // replaced with PNG asset

class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key});

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final _otpCtrl = TextEditingController();
  bool _loading = false;
  String _loadingMessage = '';
  String? _error;

  // Route arguments
  late String _phoneNumber;
  late double _latitude;
  late double _longitude;
  late String _platform;
  bool _argsLoaded = false;

  // Resend cooldown (5 minutes = 300 seconds)
  static const _resendDuration = 300;
  int _resendCooldown = _resendDuration;
  bool _canResend = false;
  Timer? _resendTimer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_argsLoaded) {
      final args =
          ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
      _phoneNumber = args?['phoneNumber'] as String? ?? '';
      _latitude = (args?['latitude'] as num?)?.toDouble() ?? 0.0;
      _longitude = (args?['longitude'] as num?)?.toDouble() ?? 0.0;
      _platform = args?['platform'] as String? ?? 'Platform 1';
      _argsLoaded = true;
      _startResendTimer();
    }
  }

  @override
  void dispose() {
    _otpCtrl.dispose();
    _resendTimer?.cancel();
    super.dispose();
  }

  // ── Timer ─────────────────────────────────────────────────────────────────

  void _startResendTimer() {
    _resendTimer?.cancel();
    setState(() {
      _resendCooldown = _resendDuration;
      _canResend = false;
    });
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _resendCooldown--;
        if (_resendCooldown <= 0) {
          _canResend = true;
          timer.cancel();
        }
      });
    });
  }

  String get _timerLabel {
    final m = (_resendCooldown ~/ 60).toString().padLeft(2, '0');
    final s = (_resendCooldown % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  // ── API helpers ───────────────────────────────────────────────────────────

  ApiService get _api {
    final settings = context.read<SettingsProvider>();
    return ApiService(baseUrl: settings.serverUrl, apiKey: settings.apiKey);
  }

  String _friendlyError(Object e) {
    final s = e.toString();
    if (s.contains('TimeoutException') || s.contains('timed out')) {
      return 'Server is taking too long. Please try again in a moment.';
    }
    if (s.contains('SocketException') ||
        s.contains('Failed host lookup') ||
        s.contains('Connection refused')) {
      return 'No internet connection. Please check your network and try again.';
    }
    return 'Something went wrong. Please try again.';
  }

  // ── Verify OTP ────────────────────────────────────────────────────────────

  Future<void> _verify() async {
    final otp = _otpCtrl.text.trim();
    final auth = context.read<AuthProvider>();
    if (otp.length < 4) {
      setState(() => _error = 'Please enter the complete OTP');
      return;
    }

    setState(() { _loading = true; _loadingMessage = 'Verifying OTP…'; _error = null; });

    try {
      final result = await _api.verifyOtpDirect(
        phoneNumber: _phoneNumber,
        otp: otp,
      );

      // Sign into Firebase with the custom token returned by the backend.
      // This satisfies the "auth != null" database rule so the announcements
      // listener can read data and push notifications flow through.
      final firebaseToken = result['firebase_token'] as String?;
      if (firebaseToken != null && firebaseToken.isNotEmpty) {
        try {
          final userCredential = await FirebaseAuth.instance.signInWithCustomToken(firebaseToken);
          debugPrint('FB - [OtpScreen] Firebase sign-in SUCCESS — uid: ${userCredential.user?.uid}');
        } catch (fbError) {
          debugPrint('FB - [OtpScreen] Firebase sign-in ERROR — $fbError');
        }
      } else {
        debugPrint('FB - [OtpScreen] Firebase sign-in SKIPPED — no firebase_token in response');
      }

      await auth.markLoggedInSession(
        mobile: _phoneNumber,
      );

      if (!mounted) return;
      setState(() { _loadingMessage = 'Logging in…'; });

      // Start 1-minute location tracking now that the user is logged in
      await TrackingService.instance.startTracking(_phoneNumber);

      if (!mounted) return;
      setState(() => _loading = false);
      Navigator.pushNamedAndRemoveUntil(context, '/feed', (_) => false);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() { _loading = false; _error = e.message; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _loading = false; _error = _friendlyError(e); });
    }
  }

  // ── Resend OTP ────────────────────────────────────────────────────────────

  Future<void> _resend() async {
    if (!_canResend) return;

    setState(() { _loading = true; _loadingMessage = 'Resending OTP…'; _error = null; });

    try {
      await _api.sendOtpWithLocation(
        phoneNumber: _phoneNumber,
        latitude: _latitude,
        longitude: _longitude,
        platform: _platform,
      );

      if (!mounted) return;
      setState(() => _loading = false);
      _otpCtrl.clear();
      _startResendTimer();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() { _loading = false; _error = e.message; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _loading = false; _error = _friendlyError(e); });
    }
  }

  // ── UI ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final maskedMobile = _phoneNumber.length > 6
        ? '${_phoneNumber.substring(0, _phoneNumber.length - 6)}XXXXXX'
        : '...';

    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      appBar: AppBar(
        backgroundColor: AppColors.darkBackground,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Verify OTP',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── WhatsApp icon ──────────────────────────────────────────
              Center(child: Image.asset('assets/images/whatsapp_logo.png', width: 56, height: 56)),
              const SizedBox(height: 20),

              // ── Instruction text ───────────────────────────────────────
              const Text(
                'OTP sent to WhatsApp',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'We sent a 6-digit code to $maskedMobile',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 36),

              // ── OTP input ──────────────────────────────────────────────
              TextField(
                controller: _otpCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                maxLength: 6,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 32,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 8,
                ),
                decoration: InputDecoration(
                  hintText: '——————',
                  hintStyle: TextStyle(
                    color: AppColors.textSecondary.withValues(alpha: 0.3),
                    fontSize: 28,
                    letterSpacing: 6,
                  ),
                  counterText: '',
                  filled: true,
                  fillColor: AppColors.cardBackground,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: AppColors.railBlue,
                      width: 2,
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 20,
                  ),
                ),
                onSubmitted: (_) => _verify(),
              ),

              // ── Error ──────────────────────────────────────────────────
              if (_error != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.alertRed.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.alertRed.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline,
                          color: AppColors.alertRed, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            color: AppColors.alertRed,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 28),

              // ── Verify button ──────────────────────────────────────────
              SizedBox(
                height: 52,
                child: ElevatedButton(
                  onPressed: _loading ? null : _verify,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.railBlue,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor:
                        AppColors.railBlue.withValues(alpha: 0.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                  child: _loading
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(
                              width: 18, height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              _loadingMessage,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        )
                      : const Text(
                          'Verify & Login',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),

              const SizedBox(height: 20),

              // ── Resend OTP ─────────────────────────────────────────────
              Center(
                child: _loading
                    ? const SizedBox.shrink()
                    : _canResend
                        ? TextButton(
                            onPressed: _resend,
                            child: const Text(
                              'Resend OTP',
                              style: TextStyle(
                                color: AppColors.railBlue,
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                          )
                        : Text(
                            'Resend OTP in $_timerLabel',
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
              ),

              const SizedBox(height: 40),

              // ── Demo mode skip ─────────────────────────────────────────
              // Center(
              //   child: TextButton(
              //     onPressed: () =>
              //         Navigator.pushReplacementNamed(context, '/feed'),
              //     child: const Text(
              //       'Continue without login (Demo mode)',
              //       style: TextStyle(
              //         color: AppColors.textSecondary,
              //         fontSize: 12,
              //       ),
              //     ),
              //   ),
              // ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}
