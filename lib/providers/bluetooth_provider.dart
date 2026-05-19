// lib/providers/bluetooth_provider.dart
//
// Manages the zone–speaker binding for this device.
//
// One binding per device:
//   Zone  ←→  Bluetooth Speaker (MAC address)
//
// Persisted in SharedPreferences so it survives restarts.
// Refreshes connection status periodically.

import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/zone_speaker.dart';
import '../services/bluetooth_service.dart';

class BluetoothProvider extends ChangeNotifier {
  // ── SharedPreferences keys ────────────────────────────────────────────────
  static const _kZone          = 'sv_bt_zone';
  static const _kCustomName    = 'sv_bt_custom_name';
  static const _kDeviceAddress = 'sv_bt_address';
  static const _kDeviceName    = 'sv_bt_device_name';

  // ── State ─────────────────────────────────────────────────────────────────
  ZoneSpeakerBinding? _binding;        // persisted zone→device pair
  List<BluetoothDeviceInfo> _paired  = [];  // bonded devices on system
  bool _btEnabled      = false;
  bool _isScanning     = false;
  bool _isConnected    = false;        // is the bound device currently in A2DP?
  String? _error;
  bool _permissionGranted = false;

  Timer? _statusTimer;

  // ── Getters ───────────────────────────────────────────────────────────────
  ZoneSpeakerBinding? get binding       => _binding;
  List<BluetoothDeviceInfo> get paired  => _paired;
  bool get btEnabled    => _btEnabled;
  bool get isScanning   => _isScanning;
  bool get isConnected  => _isConnected;
  String? get error     => _error;
  bool get permissionGranted => _permissionGranted;

  bool get hasBound     => _binding != null;

  /// Display name for the AppBar badge — e.g. "PF 1" or "ENT" or "—"
  String get zoneBadge  => _binding?.shortLabel ?? '—';

  /// Full display for the setup screen
  String get zoneFullName => _binding?.zoneLabel ?? 'No Zone Assigned';

  // ── Init ──────────────────────────────────────────────────────────────────

  BluetoothProvider() {
    _init();
  }

  Future<void> _init() async {
    try {
      await _loadBinding();
      await _checkBtEnabled();
      if (_btEnabled && _binding != null) {
        await refreshConnectionStatus();
      }
    } catch (_) {
      // Bluetooth plugin may not be available — continue gracefully
    }
    _statusTimer = Timer.periodic(
      const Duration(seconds: 8),
      (_) => refreshConnectionStatus(),
    );
  }

  Future<void> _checkBtEnabled() async {
    try {
      _btEnabled = await BluetoothService.isEnabled();
    } catch (_) {
      _btEnabled = false;
    }
    notifyListeners();
  }

  // ── Runtime permissions ───────────────────────────────────────────────────

  /// Requests all Bluetooth runtime permissions required for Android 12+.
  /// Returns true if all needed permissions are granted.
  Future<bool> requestBluetoothPermissions() async {
    if (!Platform.isAndroid) {
      _permissionGranted = true;
      return true;
    }

    // Android 12+ (API 31+) needs BLUETOOTH_CONNECT + BLUETOOTH_SCAN
    // Android ≤11 needs BLUETOOTH + ACCESS_FINE_LOCATION
    final statuses = await [
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
      Permission.bluetooth,
      Permission.locationWhenInUse,
    ].request();

    final connectGranted =
        statuses[Permission.bluetoothConnect]?.isGranted ?? false;
    final scanGranted =
        statuses[Permission.bluetoothScan]?.isGranted ?? false;
    final locationGranted =
        statuses[Permission.locationWhenInUse]?.isGranted ?? false;

    // On Android 12+ we need CONNECT + SCAN; on older we need location
    _permissionGranted = (connectGranted && scanGranted) || locationGranted;

    if (!_permissionGranted) {
      _error = 'Bluetooth permission denied. '
          'Please grant Bluetooth permissions in app settings.';
    } else {
      _error = null;
    }

    notifyListeners();
    return _permissionGranted;
  }

  // ── Load / save binding ───────────────────────────────────────────────────

  Future<void> _loadBinding() async {
    final prefs = await SharedPreferences.getInstance();
    final zone     = prefs.getString(_kZone);
    final address  = prefs.getString(_kDeviceAddress);
    final name     = prefs.getString(_kDeviceName);
    if (zone != null && address != null && name != null) {
      final stationZone = StationZone.values.firstWhere(
        (z) => z.name == zone,
        orElse: () => StationZone.pf1,
      );
      _binding = ZoneSpeakerBinding(
        zone: stationZone,
        customZoneName: prefs.getString(_kCustomName),
        deviceAddress: address,
        deviceName: name,
      );
    }
    notifyListeners();
  }

  Future<void> _saveBinding(ZoneSpeakerBinding b) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kZone,          b.zone.name);
    await prefs.setString(_kDeviceAddress, b.deviceAddress);
    await prefs.setString(_kDeviceName,    b.deviceName);
    if (b.customZoneName != null) {
      await prefs.setString(_kCustomName, b.customZoneName!);
    } else {
      await prefs.remove(_kCustomName);
    }
  }

  Future<void> _clearBinding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kZone);
    await prefs.remove(_kDeviceAddress);
    await prefs.remove(_kDeviceName);
    await prefs.remove(_kCustomName);
  }

  // ── Scan paired devices ───────────────────────────────────────────────────

  /// Fetches all bonded BT devices from the system.
  /// Requests runtime permissions first on Android 12+.
  Future<void> refreshPairedDevices() async {
    // Step 1: Request permissions
    final granted = await requestBluetoothPermissions();
    if (!granted) {
      notifyListeners();
      return;
    }

    // Step 2: Check BT is enabled
    try {
      _btEnabled = await BluetoothService.isEnabled();
    } catch (_) {
      _btEnabled = false;
    }
    if (!_btEnabled) {
      _error = 'Bluetooth is turned off. Enable it in device settings.';
      notifyListeners();
      return;
    }

    _isScanning = true;
    _error = null;
    notifyListeners();

    try {
      _paired = await BluetoothService.getBondedDevices();
      // Merge live connection status into list
      await _mergeConnectionStatus();
    } on BluetoothPermissionException catch (e) {
      _error = e.toString();
    } catch (e) {
      _error = 'Failed to scan: $e';
    } finally {
      _isScanning = false;
      notifyListeners();
    }
  }

  // ── Connection status ─────────────────────────────────────────────────────

  Future<void> refreshConnectionStatus() async {
    if (_binding == null) return;
    try {
      final connected = await BluetoothService.getConnectedA2dpAddresses();
      final wasConnected = _isConnected;
      _isConnected = connected.contains(_binding!.deviceAddress);

      // Update paired list connection flags
      _paired = _paired.map((d) {
        return d.copyWith(isConnected: connected.contains(d.address));
      }).toList();

      if (wasConnected != _isConnected) notifyListeners();
    } catch (_) {
      // Silent — don't disrupt UI for background poll
    }
  }

  Future<void> _mergeConnectionStatus() async {
    if (_binding == null) return;
    try {
      final connected = await BluetoothService.getConnectedA2dpAddresses();
      _isConnected = connected.contains(_binding!.deviceAddress);
      _paired = _paired.map((d) {
        return d.copyWith(isConnected: connected.contains(d.address));
      }).toList();
    } catch (_) {
      // Bluetooth plugin may not be available
    }
  }

  // ── Bind / Unbind ─────────────────────────────────────────────────────────

  /// Binds [device] to [zone] for this staff device.  Persisted immediately.
  Future<void> bind({
    required BluetoothDeviceInfo device,
    required StationZone zone,
    String? customZoneName,
  }) async {
    _binding = ZoneSpeakerBinding(
      zone: zone,
      customZoneName: customZoneName,
      deviceAddress: device.address,
      deviceName: device.name,
    );
    await _saveBinding(_binding!);
    await refreshConnectionStatus();
    notifyListeners();
  }

  Future<void> unbind() async {
    _binding = null;
    _isConnected = false;
    await _clearBinding();
    notifyListeners();
  }

  // ── Audio routing ─────────────────────────────────────────────────────────

  /// Call this before starting audio playback.
  /// Routes media audio to the bound BT speaker if it is connected.
  ///
  /// Returns `true` if the bound speaker is connected and routing was set.
  /// Returns `false` if no binding or device not connected (audio plays through
  /// default output — usually phone speaker or any currently active BT device).
  Future<bool> routeAudioToBoundSpeaker() async {
    if (_binding == null) return false;
    await refreshConnectionStatus();
    if (!_isConnected) return false;
    await BluetoothService.setPreferredAudioDevice(_binding!.deviceAddress);
    return true;
  }

  Future<void> clearAudioRouting() async {
    await BluetoothService.clearPreferredAudioDevice();
  }

  // ── Cleanup ───────────────────────────────────────────────────────────────

  @override
  void dispose() {
    _statusTimer?.cancel();
    super.dispose();
  }
}
