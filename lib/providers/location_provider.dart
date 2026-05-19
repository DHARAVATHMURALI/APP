// lib/providers/location_provider.dart
//
// Captures GPS coordinates on startup and every 15 minutes, then POSTs
// {lat, lng, timestamp} to the backend via ApiService.postLocation().
//
// Requires:
//   - geolocator: ^12.0.0  in pubspec.yaml
//   - ACCESS_FINE_LOCATION + ACCESS_COARSE_LOCATION in AndroidManifest.xml
//   - permission_handler: ^11.3.0

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'auth_provider.dart';
import 'settings_provider.dart';

class LocationProvider extends ChangeNotifier {
  final AuthProvider     _authProvider;
  final SettingsProvider _settingsProvider;

  Timer?    _timer;
  double?   _lat;
  double?   _lng;
  DateTime? _lastUpdated;
  String?   _error;
  bool      _permissionGranted = false;
  bool      _tracking          = false;

  // ── Getters ───────────────────────────────────────────────────────────────
  double?   get lat             => _lat;
  double?   get lng             => _lng;
  DateTime? get lastUpdated     => _lastUpdated;
  String?   get error           => _error;
  bool      get permissionGranted => _permissionGranted;
  bool      get tracking          => _tracking;
  bool      get hasLocation => _lat != null && _lng != null;

  // ── Constructor ───────────────────────────────────────────────────────────

  LocationProvider({
    required AuthProvider     authProvider,
    required SettingsProvider settingsProvider,
  })  : _authProvider     = authProvider,
        _settingsProvider = settingsProvider {
    // Start tracking once providers are ready
    _startTracking();
  }

  // ── Start / Stop ──────────────────────────────────────────────────────────

  Future<void> _startTracking() async {
    final granted = await _requestPermission();
    if (!granted) return;

    _tracking = true;
    notifyListeners();

    // Capture immediately on start
    await _captureAndPost();

    // Then every 15 minutes
    _timer = Timer.periodic(const Duration(minutes: 15), (_) async {
      await _captureAndPost();
    });
  }

  Future<void> stopTracking() async {
    _timer?.cancel();
    _timer    = null;
    _tracking = false;
    notifyListeners();
  }

  /// Force a manual GPS capture + post (e.g., called from settings debug)
  Future<void> refreshNow() async {
    await _captureAndPost();
  }

  // ── Permission ────────────────────────────────────────────────────────────

  Future<bool> _requestPermission() async {
    // Check if location services are enabled on the device
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _error = 'Location services are disabled on this device.';
      notifyListeners();
      return false;
    }

    // Request permission via permission_handler
    final status = await Permission.locationWhenInUse.request();
    if (status.isGranted) {
      _permissionGranted = true;
      _error = null;
      notifyListeners();
      return true;
    }

    if (status.isPermanentlyDenied) {
      _error = 'Location permission permanently denied. '
          'Enable it in app settings.';
    } else {
      _error = 'Location permission denied.';
    }
    _permissionGranted = false;
    notifyListeners();
    return false;
  }

  // ── Capture + Post ────────────────────────────────────────────────────────

  Future<void> _captureAndPost() async {
    try {
      // Get current position with high accuracy
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 15),
      );

      _lat         = position.latitude;
      _lng         = position.longitude;
      _lastUpdated = DateTime.now();
      _error       = null;
      notifyListeners();

      // Post to backend (fire-and-forget, non-critical)
      await _postToBackend(position.latitude, position.longitude);
    } on LocationServiceDisabledException {
      _error = 'Location services disabled.';
      notifyListeners();
    } on PermissionDeniedException {
      _error = 'Location permission denied.';
      _permissionGranted = false;
      notifyListeners();
    } catch (e) {
      // Don't surface GPS errors to user; just log silently
      debugPrint('[LocationProvider] GPS error: $e');
    }
  }

  Future<void> _postToBackend(double lat, double lng) async {
    try {
      final api = _settingsProvider.apiService;
      if (api == null) return;

      await api.postLocation(
        lat:       lat,
        lng:       lng,
        timestamp: DateTime.now(),
        authToken: _authProvider.token,
        userId:    _authProvider.userId,
      );
    } catch (e) {
      // Non-critical — GPS posting failure must not affect app functionality
      debugPrint('[LocationProvider] POST error: $e');
    }
  }

  // ── Cleanup ───────────────────────────────────────────────────────────────

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
