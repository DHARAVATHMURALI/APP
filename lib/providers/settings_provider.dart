// lib/providers/settings_provider.dart
//
// Persists app configuration using SharedPreferences:
//   - Server base URL
//   - API bearer token
//   - Auto-play toggle (true = play next automatically)
//   - Audio output mode
//
// Also constructs and exposes an ApiService instance ready to use.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_service.dart';
import '../services/bluetooth_service.dart';

// ── Audio output mode ─────────────────────────────────────────────────────────
// Three hardware outputs supported by the Android platform channel.
enum AudioOutputMode {
  aux,          // Wired AUX / headset
  phoneSpeaker, // Built-in speaker / earpiece
  bluetooth,    // Bluetooth A2DP speaker
}

extension AudioOutputModeX on AudioOutputMode {
  String get displayName {
    switch (this) {
      case AudioOutputMode.aux:          return 'AUX / Wired';
      case AudioOutputMode.phoneSpeaker: return 'Phone Speaker';
      case AudioOutputMode.bluetooth:    return 'Bluetooth';
    }
  }

  IconData get icon {
    switch (this) {
      case AudioOutputMode.aux:          return Icons.headset;
      case AudioOutputMode.phoneSpeaker: return Icons.volume_up;
      case AudioOutputMode.bluetooth:    return Icons.bluetooth_audio;
    }
  }

  /// Native string sent to Android platform channel
  String get nativeKey {
    switch (this) {
      case AudioOutputMode.aux:          return 'aux';
      case AudioOutputMode.phoneSpeaker: return 'phone';
      case AudioOutputMode.bluetooth:    return 'bluetooth';
    }
  }
}

class SettingsProvider extends ChangeNotifier {
  // ── Preference keys ───────────────────────────────────────────────────────
  static const _keyServerUrl = 'server_url';
  static const _keyApiKey = 'api_key';
  static const _keyAutoPlay = 'auto_play';
  static const _keyAudioMode = 'audio_output_mode';
  static const _keySelectedPlatforms = 'selected_platforms';

  // ── Production defaults ───────────────────────────────────────────────────
  static const _defaultServerUrl =
      'https://crowdanalytics-api.tride.live/api';
  static const _defaultApiKey = 'Tride@2025';

  // ── State ─────────────────────────────────────────────────────────────────
  String _serverUrl = _defaultServerUrl;
  String _apiKey    = _defaultApiKey;
  bool   _autoPlay  = false;
  AudioOutputMode _audioMode = AudioOutputMode.phoneSpeaker;
  Set<int> _selectedPlatforms = Set<int>.from(
    List<int>.generate(10, (index) => index + 1),
  );

  final bool _isLoading = false;
  String? _connectionStatus; // null = not tested, 'ok', 'fail', 'testing'

  // ── Getters ───────────────────────────────────────────────────────────────
  String get serverUrl => _serverUrl;
  String get apiKey    => _apiKey;
  bool   get autoPlay  => _autoPlay;
  AudioOutputMode get audioMode => _audioMode;
  Set<int> get selectedPlatforms => Set.unmodifiable(_selectedPlatforms);
  bool   get isLoading => _isLoading;
  String? get connectionStatus => _connectionStatus;

  bool get isConfigured => _serverUrl.isNotEmpty;

  /// Ready-to-use API service, or null if server URL not configured.
  ApiService? get apiService {
    if (_serverUrl.isEmpty) return null;
    return ApiService(baseUrl: _serverUrl, apiKey: _apiKey);
  }

  // ── Init ──────────────────────────────────────────────────────────────────

  SettingsProvider() {
    _loadFromPrefs();
  }

  Future<void> _loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    // Use stored value if available, otherwise fall back to production defaults
    _serverUrl = prefs.getString(_keyServerUrl) ?? _defaultServerUrl;
    _apiKey    = prefs.getString(_keyApiKey)    ?? _defaultApiKey;
    _autoPlay  = prefs.getBool(_keyAutoPlay)    ?? false;
    final savedPlatforms = prefs.getStringList(_keySelectedPlatforms);
    if (savedPlatforms != null) {
      _selectedPlatforms = savedPlatforms
          .map(int.tryParse)
          .whereType<int>()
          .where((platform) => platform >= 1 && platform <= 10)
          .toSet();
    }

    final savedMode = prefs.getInt(_keyAudioMode);
    _audioMode = savedMode != null
        ? AudioOutputMode.values[savedMode.clamp(0, AudioOutputMode.values.length - 1)]
        : AudioOutputMode.phoneSpeaker;

    notifyListeners();
  }

  Future<void> setSelectedPlatforms(Iterable<int> platforms) async {
    _selectedPlatforms =
        platforms.where((platform) => platform >= 1 && platform <= 10).toSet();
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _keySelectedPlatforms,
      (_selectedPlatforms.toList()..sort())
          .map((platform) => platform.toString())
          .toList(),
    );
  }

  // ── Setters ───────────────────────────────────────────────────────────────

  /// Toggle auto-play on/off and persist immediately.
  Future<void> toggleAutoPlay() async {
    _autoPlay = !_autoPlay;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAutoPlay, _autoPlay);
  }

  /// Sets audio output mode, persists, and routes audio via platform channel.
  Future<bool> setAudioMode(AudioOutputMode mode) async {
    _audioMode = mode;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyAudioMode, mode.index);

    // Actually route the audio on the device
    final success = await BluetoothService.setAudioOutputMode(mode.nativeKey);
    return success;
  }

  /// Save server URL + API key (called from Settings screen).
  Future<void> saveServerConfig({
    required String serverUrl,
    required String apiKey,
  }) async {
    _serverUrl = serverUrl.trim().isEmpty ? _defaultServerUrl : serverUrl.trim();
    _apiKey    = apiKey.trim().isEmpty    ? _defaultApiKey    : apiKey.trim();
    _connectionStatus = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyServerUrl, _serverUrl);
    await prefs.setString(_keyApiKey, _apiKey);
  }

  // ── Connection test ───────────────────────────────────────────────────────

  Future<void> testConnection() async {
    if (_serverUrl.isEmpty) {
      _connectionStatus = 'fail';
      notifyListeners();
      return;
    }

    _connectionStatus = 'testing';
    notifyListeners();

    final ok = await ApiService(
      baseUrl: _serverUrl,
      apiKey: _apiKey,
    ).testConnection();

    _connectionStatus = ok ? 'ok' : 'fail';
    notifyListeners();
  }

  // ── Reset ─────────────────────────────────────────────────────────────────

  Future<void> clearConnectionStatus() async {
    _connectionStatus = null;
    notifyListeners();
  }
}
