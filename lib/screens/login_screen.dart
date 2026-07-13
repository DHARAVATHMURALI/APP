// lib/screens/login_screen.dart
//
// Step 1 of WhatsApp OTP login: user enters their mobile number.
// On submit, sends OTP via backend → navigates to OtpScreen.
//
// Location flow:
//   1. Request permission on init.
//   2. Start a continuous position stream (distanceFilter: 0 — updates even when stationary).
//   3. Show live lat/lng in the top bar as soon as the first fix arrives.
//   4. lat/lng are passed to OtpScreen and forwarded to the OTP API call.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import '../providers/settings_provider.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey    = GlobalKey<FormState>();
  final _mobileCtrl = TextEditingController();

  static const List<String> _platformOptions = [
    'Platform 1', 'Platform 2', 'Platform 3', 'Platform 4', 'Platform 5',
    'Platform 6', 'Platform 7', 'Platform 8', 'Platform 9', 'Platform 10',
  ];

  bool    _loading          = false;
  String  _loadingMessage   = '';
  String? _error;
  String  _selectedPlatform = 'Platform 1';

  // ── Location state ─────────────────────────────────────────────────────────
  double? _latitude;
  double? _longitude;
  bool    _locationLoading  = true;   // true until first fix or fatal error
  String  _locationError    = '';

  StreamSubscription<Position>? _positionSub;

  @override
  void initState() {
    super.initState();
    _startLocation();
  }

  @override
  void dispose() {
    _mobileCtrl.dispose();
    _positionSub?.cancel();
    super.dispose();
  }

  // ── Location ───────────────────────────────────────────────────────────────

  Future<void> _startLocation() async {
    // 1. Ensure location services are on
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (!mounted) return;
      setState(() {
        _locationLoading = false;
        _locationError   = 'GPS is disabled. Please enable it and reopen the app.';
      });
      return;
    }

    // 2. Request permission
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      if (!mounted) return;
      setState(() {
        _locationLoading = false;
        _locationError   = permission == LocationPermission.deniedForever
            ? 'Location permission permanently denied. Enable it in app settings.'
            : 'Location permission denied.';
      });
      return;
    }

    // 3. Start continuous stream — distanceFilter: 0 delivers every GPS fix,
    //    so we get updates even when the device is stationary.
    _positionSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy:       LocationAccuracy.high,
        distanceFilter: 0,
      ),
    ).listen(
      (Position pos) {
        if (!mounted) return;
        setState(() {
          _latitude        = pos.latitude;
          _longitude       = pos.longitude;
          _locationLoading = false;
          _locationError   = '';
        });
      },
      onError: (Object e) {
        debugPrint('[LoginScreen] position stream error: $e');
        if (!mounted) return;
        // Only update error state if we haven't got a fix yet
        if (_latitude == null) {
          setState(() {
            _locationLoading = false;
            _locationError   = 'Location error. Check GPS settings.';
          });
        }
      },
    );

    // 4. Kick off a one-shot fetch in parallel so the first fix arrives faster
    //    than waiting for the stream's first event (stream can take 1-3 s).
    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit:       const Duration(seconds: 15),
      );
      if (!mounted) return;
      // Only apply if the stream hasn't already updated us
      if (_latitude == null) {
        setState(() {
          _latitude        = pos.latitude;
          _longitude       = pos.longitude;
          _locationLoading = false;
          _locationError   = '';
        });
      }
    } catch (e) {
      debugPrint('[LoginScreen] getCurrentPosition error: $e');
      // Stream will still provide updates — don't surface this error
      if (!mounted) return;
      if (_latitude == null) {
        setState(() => _locationLoading = false);
      }
    }
  }

  // ── Error helper ───────────────────────────────────────────────────────────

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

  // ── Submit ─────────────────────────────────────────────────────────────────

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_latitude == null || _longitude == null) {
      setState(() => _error = 'Location not available. Enable GPS and try again.');
      return;
    }

    setState(() { _loading = true; _loadingMessage = 'Sending OTP…'; _error = null; });

    final settings = context.read<SettingsProvider>();
    final api      = ApiService(
      baseUrl: settings.serverUrl,
      apiKey:  settings.apiKey,
    );

    final mobile = _mobileCtrl.text.trim();
    final phone  = '+91$mobile';

    try {
      await api.sendOtpWithLocation(
        phoneNumber: phone,
        latitude:    _latitude!,
        longitude:   _longitude!,
        platform:    _selectedPlatform,
      );

      if (!mounted) return;
      setState(() => _loading = false);
      Navigator.pushNamed(context, '/otp', arguments: {
        'phoneNumber': phone,
        'latitude':    _latitude!,
        'longitude':   _longitude!,
        'platform':    _selectedPlatform,
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() { _loading = false; _error = e.message; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _loading = false; _error = _friendlyError(e); });
    }
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 40),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [

                // ── Location bar ────────────────────────────────────────────
                _LocationBar(
                  latitude:  _latitude,
                  longitude: _longitude,
                  isLoading: _locationLoading,
                  error:     _locationError,
                ),
                const SizedBox(height: 20),

                // ── Logo ────────────────────────────────────────────────────
                Center(
                  child: Container(
                    width: 90, height: 90,
                    decoration: BoxDecoration(
                      color: AppColors.railBlueDark,
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [
                        BoxShadow(
                          color:      AppColors.railBlue.withValues(alpha: 0.4),
                          blurRadius: 20,
                          offset:     const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.campaign, size: 50, color: Colors.white),
                  ),
                ),
                const SizedBox(height: 24),

                // ── Title ────────────────────────────────────────────────────
                const Center(
                  child: Text(
                    'SurakshaAI Voice',
                    style: TextStyle(
                      color:       AppColors.textPrimary,
                      fontSize:    28,
                      fontWeight:  FontWeight.w900,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                const Center(

                  child: Text(
                    'Login with WhatsApp OTP',
                    // 'Login with Mobile Number',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
                  ),
                ),
                const SizedBox(height: 48),

                // ── WhatsApp badge ───────────────────────────────────────────
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF075E54).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFF25D366).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Image.asset('assets/images/whatsapp_logo.png', width: 22, height: 22),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          "We'll send a one-time password to your WhatsApp number.",
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),

                // ── Mobile input ─────────────────────────────────────────────
                const Text(
                  'Mobile Number',
                  style: TextStyle(
                    color:      AppColors.textSecondary,
                    fontSize:   13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller:       _mobileCtrl,
                  keyboardType:     TextInputType.phone,
                  inputFormatters:  [FilteringTextInputFormatter.digitsOnly],
                  maxLength:        10,
                  style: const TextStyle(
                    color:         AppColors.textPrimary,
                    fontSize:      18,
                    letterSpacing: 1.2,
                  ),
                  decoration: InputDecoration(
                    hintText: 'XXXXXXXXXX',
                    hintStyle: TextStyle(
                      color:    AppColors.textSecondary.withValues(alpha: 0.5),
                      fontSize: 16,
                    ),
                    prefixIcon: const Padding(
                      padding: EdgeInsets.only(left: 14, right: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.phone, color: AppColors.railBlue, size: 20),
                          SizedBox(width: 6),
                          Text(
                            '+91',
                            style: TextStyle(
                              color:         AppColors.textPrimary,
                              fontSize:      18,
                              fontWeight:    FontWeight.w700,
                              letterSpacing: 1,
                            ),
                          ),
                        ],
                      ),
                    ),
                    counterText: '',
                    filled:      true,
                    fillColor:   AppColors.cardBackground,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide:   BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.railBlue, width: 1.5),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().length < 10) {
                      return 'Enter a valid 10-digit mobile number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 8),
                const Text(
                  'Enter your 10-digit mobile number',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 18),

                // ── Platform dropdown ────────────────────────────────────────
                const Text(
                  'Platform',
                  style: TextStyle(
                    color:      AppColors.textSecondary,
                    fontSize:   13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value:         _selectedPlatform,
                  dropdownColor: AppColors.cardBackground,
                  iconEnabledColor: AppColors.textSecondary,
                  decoration: InputDecoration(
                    filled:    true,
                    fillColor: AppColors.cardBackground,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide:   BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.railBlue, width: 1.5),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  ),
                  style: const TextStyle(
                    color:      AppColors.textPrimary,
                    fontSize:   16,
                    fontWeight: FontWeight.w600,
                  ),
                  items: _platformOptions
                      .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _selectedPlatform = v);
                  },
                ),

                // ── Error ────────────────────────────────────────────────────
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color:  AppColors.alertRed.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.alertRed.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline, color: AppColors.alertRed, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _error!,
                            style: const TextStyle(color: AppColors.alertRed, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 32),

                // ── Submit button ────────────────────────────────────────────
                SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _loading ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.railBlue,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: AppColors.railBlue.withValues(alpha: 0.5),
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
                            'Login',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                          ),
                  ),
                ),

                const SizedBox(height: 24),

                // ── Demo mode ────────────────────────────────────────────────
                // Center(
                //   child: TextButton(
                //     onPressed: () => Navigator.pushReplacementNamed(context, '/feed'),
                //     child: const Text(
                //       'Continue without login (Demo mode)',
                //       style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                //     ),
                //   ),
                // ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Location status bar ────────────────────────────────────────────────────────

class _LocationBar extends StatelessWidget {
  final double? latitude;
  final double? longitude;
  final bool    isLoading;
  final String  error;

  const _LocationBar({
    required this.latitude,
    required this.longitude,
    required this.isLoading,
    required this.error,
  });

  @override
  Widget build(BuildContext context) {
    final hasCoords = latitude != null && longitude != null;

    final Color bgColor;
    final Color borderColor;
    final Widget content;

    if (isLoading) {
      bgColor     = AppColors.railBlueDark.withValues(alpha: 0.4);
      borderColor = AppColors.railBlue.withValues(alpha: 0.3);
      content = const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 14, height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color:       AppColors.railBlueLight,
            ),
          ),
          SizedBox(width: 8),
          Text(
            'Getting location…',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
        ],
      );
    } else if (hasCoords) {
      bgColor     = AppColors.playGreen.withValues(alpha: 0.1);
      borderColor = AppColors.playGreen.withValues(alpha: 0.3);
      content = Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.location_on, color: AppColors.playGreen, size: 16),
          const SizedBox(width: 6),
          Text(
            '${latitude!.toStringAsFixed(5)}, ${longitude!.toStringAsFixed(5)}',
            style: const TextStyle(
              color:         AppColors.textPrimary,
              fontSize:      13,
              fontWeight:    FontWeight.w600,
              letterSpacing: 0.3,
            ),
          ),
        ],
      );
    } else {
      bgColor     = AppColors.priorityHigh.withValues(alpha: 0.1);
      borderColor = AppColors.priorityHigh.withValues(alpha: 0.3);
      content = Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.location_off, color: AppColors.priorityHigh, size: 16),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              error.isNotEmpty ? error : 'Location unavailable',
              style: const TextStyle(color: AppColors.priorityHigh, fontSize: 12),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color:        bgColor,
        borderRadius: BorderRadius.circular(10),
        border:       Border.all(color: borderColor),
      ),
      child: content,
    );
  }
}
