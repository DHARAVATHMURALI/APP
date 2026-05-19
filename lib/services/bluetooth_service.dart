// lib/services/bluetooth_service.dart
//
// Flutter side of the native Bluetooth MethodChannel.
// Channel name: "com.surakshavoice/bluetooth"
//
// The Kotlin implementation lives in MainActivity.kt.
// See android_main_activity_patch.kt for the full native code.

import 'package:flutter/services.dart';
import '../models/zone_speaker.dart';

class BluetoothService {
  static const _channel = MethodChannel('com.surakshavoice/bluetooth');

  // ── Availability ──────────────────────────────────────────────────────────

  /// Returns true if Bluetooth adapter exists and is turned on.
  static Future<bool> isEnabled() async {
    try {
      final result = await _channel.invokeMethod<bool>('isBluetoothEnabled');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  // ── Paired (bonded) devices ───────────────────────────────────────────────

  /// Returns all devices that are bonded (paired) in the system Bluetooth settings.
  /// These do NOT need to be connected right now.
  static Future<List<BluetoothDeviceInfo>> getBondedDevices() async {
    try {
      final raw = await _channel
          .invokeListMethod<Map>('getBondedDevices');
      if (raw == null) return [];

      final connected = await getConnectedA2dpAddresses();

      return raw.map((item) {
        final name = item['name'] as String? ?? 'Unknown Device';
        final address = item['address'] as String? ?? '';
        return BluetoothDeviceInfo(
          name: name,
          address: address,
          isConnected: connected.contains(address),
        );
      }).toList();
    } on PlatformException catch (e) {
      if (e.code == 'PERMISSION_DENIED') {
        throw BluetoothPermissionException();
      }
      return [];
    } on MissingPluginException {
      return [];
    }
  }

  // ── Connected A2DP devices ────────────────────────────────────────────────

  /// Returns MAC addresses of devices currently connected via A2DP (audio) profile.
  static Future<Set<String>> getConnectedA2dpAddresses() async {
    try {
      final raw = await _channel
          .invokeListMethod<Map>('getConnectedA2dpDevices');
      if (raw == null) return {};
      return raw
          .map((item) => item['address'] as String? ?? '')
          .where((a) => a.isNotEmpty)
          .toSet();
    } catch (_) {
      return {};
    }
  }

  // ── Audio routing ─────────────────────────────────────────────────────────

  /// Instructs Android to route media audio to the given Bluetooth device.
  /// Requires API 28+.  Silently ignored on older devices.
  ///
  /// Call this before starting playback when a specific zone speaker must
  /// receive the audio.
  static Future<void> setPreferredAudioDevice(String deviceAddress) async {
    try {
      await _channel.invokeMethod('setPreferredAudioDevice', {
        'address': deviceAddress,
      });
    } catch (_) {
      // Non-fatal: audio will still play through system default output
    }
  }

  /// Clears any explicit audio device preference, restoring system routing.
  static Future<void> clearPreferredAudioDevice() async {
    try {
      await _channel.invokeMethod('clearPreferredAudioDevice');
    } catch (_) {
      // ignore
    }
  }

  /// Sets the audio output mode on Android.
  /// [mode] must be one of: 'phone', 'aux', 'bluetooth'
  ///
  /// Returns true if routing was successfully changed.
  static Future<bool> setAudioOutputMode(String mode) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'setAudioOutputMode',
        {'mode': mode},
      );
      return result ?? false;
    } catch (_) {
      return false;
    }
  }
}

class BluetoothPermissionException implements Exception {
  @override
  String toString() => 'Bluetooth permission denied. '
      'Grant BLUETOOTH_CONNECT permission in app settings.';
}
