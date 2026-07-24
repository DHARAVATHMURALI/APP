// lib/services/tracking_service.dart
//
// 10-second periodic user location tracking that works on any screen,
// in foreground, background, and minimized states until logout.
//
// ── How live location works ───────────────────────────────────────────────────
//
// A continuous Geolocator.getPositionStream() runs inside the background
// isolate and writes every GPS fix into the top-level [_bgLatestPosition]
// variable (updated in real-time as the device moves — every few seconds).
//
// Every 10 seconds the Timer reads [_bgLatestPosition] (always the freshest
// available coordinate) and POSTs it to the tracking API.  On the very first
// tick, if the stream has not yet fired, it falls back to a one-shot
// getCurrentPosition() call so the first API call is never skipped.
//
// This pattern is:
//   • Real-time   : position is seconds-old, never stale
//   • Battery-safe: GPS hardware is already warm; no cold-start per tick
//   • Reliable    : stream + getCurrentPosition fallback covers edge cases
//
// Each POST uses a 10s request timeout with a single 2s-backoff retry, so a
// stalled attempt can't stack into the next 10s tick under normal conditions.
//
// ── Background execution ──────────────────────────────────────────────────────
//
// Android: flutter_background_service runs this code as an Android foreground
//          service (persistent notification).  stopWithTask=false in the
//          manifest keeps it alive even after the user swipes the app away.
//
// iOS    : Runs while the app is in the foreground or using Background App
//          Refresh.  True 10-second background execution is not guaranteed by
//          iOS — this is a platform limitation.
//
// ── Tracking API ──────────────────────────────────────────────────────────────
//
//   POST http://127.0.0.1:8000/api/tracking-user
//   {
//     "phoneNumber": "+91XXXXXXXXXX",   // logged-in user
//     "latitude":    17.4331293,        // live GPS – updated every ~1-3 s
//     "longitude":   78.5015497,        // live GPS – updated every ~1-3 s
//     "platform":    ""                 // always empty string
//   }
//
// ── Logout API ────────────────────────────────────────────────────────────────
//
//   POST http://127.0.0.1:8000/api/logout-user
//   { "phoneNumber": "+91XXXXXXXXXX" }

import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/rtdb_models.dart';

// ── Constants ─────────────────────────────────────────────────────────────────

const String _trackingUrl  = 'https://crowdanalytics-api.tride.live/api/tracking-user';
const String _logoutUrl    = 'https://crowdanalytics-api.tride.live/api/logout-user';
const String _prefKeyPhone = 'sv_tracking_phone';

// ── Top-level state for the background isolate ────────────────────────────────
//
// These live in the background isolate's memory.  Because every isolate has its
// own heap, these are completely separate from any same-named variables in the
// main isolate — there is no conflict.

Position? _bgLatestPosition;           // Updated continuously by the GPS stream
StreamSubscription<Position>? _bgPositionSub; // The live GPS stream subscription

// ── Background RTDB notification state ───────────────────────────────────────
//
// These top-level variables live in the background isolate's heap.
// They mirror the logic in FirebaseRtdbService (main isolate) but run
// independently so notifications keep firing even when the app is killed.
// SharedPreferences keys are intentionally the SAME as FirebaseRtdbService so
// both isolates share the same "last seen" timestamps — this means:
//   • When the main isolate updates a timestamp, the background isolate won't
//     re-notify for the same data → no duplicate notifications.
//   • When the app is killed (main isolate gone), background isolate persists
//     its own updates → killed-state recovery still works on next launch.

const String _bgDbUrl      = 'https://tridemobility-default-rtdb.asia-southeast1.firebasedatabase.app';
const String _bgKeySeenAnn = 'rtdb_seen_ann_v1';   // same key as FirebaseRtdbService
const String _bgKeyCongTime= 'rtdb_seen_cong_v1';  // same key as FirebaseRtdbService

StreamSubscription<DatabaseEvent>? _bgRecentSub;
StreamSubscription<DatabaseEvent>? _bgCongestionSub;
FlutterLocalNotificationsPlugin?   _bgLocalNotif;

// In-memory dedup state for the background isolate
final Map<String, DateTime> _bgSeenAnnTimes = {};
DateTime? _bgLastCongTime;
bool _bgRecentReady = false;
bool _bgCongReady   = false;

// ── Background RTDB: init local notifications ─────────────────────────────────

Future<void> _initBgLocalNotifications() async {
  _bgLocalNotif = FlutterLocalNotificationsPlugin();
  await _bgLocalNotif!.initialize(
    const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    ),
  );

  final plugin = _bgLocalNotif!.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();

  // Same channel ID and sound as NotificationService in the main isolate.
  await plugin?.createNotificationChannel(const AndroidNotificationChannel(
    'suraksha_alerts_v2',
    'Suraksha Alerts',
    description: 'Live railway alerts and announcements',
    importance: Importance.high,
    playSound: true,
    sound: RawResourceAndroidNotificationSound('buzzer'),
    enableVibration: true,
    showBadge: true,
  ));

  debugPrint('[TrackingBG] ✓ Local notifications ready');
}

// ── Background RTDB: start listeners ─────────────────────────────────────────

Future<void> _startBgRtdbListeners() async {
  try {
    // Firebase must be initialized in every isolate that uses it.
    // DartPluginRegistrant.ensureInitialized() (called before this) sets up
    // the native plugin bridge; Firebase.initializeApp() completes the setup.
    try {
      await Firebase.initializeApp();
    } catch (_) {
      // Already initialized — safe to ignore
    }

    debugPrint('[TrackingBG] RTDB URL  : $_bgDbUrl');
    debugPrint('[TrackingBG] RTDB Path1: announcements/recent');
    debugPrint('[TrackingBG] RTDB Path2: announcements/congestion');

    final db = FirebaseDatabase.instanceFor(
      app: Firebase.app(),
      databaseURL: _bgDbUrl,
    );

    _bgRecentSub?.cancel();
    _bgRecentSub = db.ref('announcements/recent').onValue.listen(
      (event) {
        debugPrint('[TrackingBG] RTDB ← snapshot: announcements/recent');
        _onBgRecentData(event.snapshot.value);
      },
      onError: (Object e) => debugPrint('[TrackingBG] RTDB recent error: $e'),
    );

    _bgCongestionSub?.cancel();
    _bgCongestionSub = db.ref('announcements/congestion').onValue.listen(
      (event) {
        debugPrint('[TrackingBG] RTDB ← snapshot: announcements/congestion');
        _onBgCongestionData(event.snapshot.value);
      },
      onError: (Object e) => debugPrint('[TrackingBG] RTDB congestion error: $e'),
    );

    debugPrint('[TrackingBG] ✓ RTDB listeners attached');
  } catch (e) {
    debugPrint('[TrackingBG] ✗ RTDB init error: $e');
  }
}

// ── Background RTDB: stop listeners ──────────────────────────────────────────

void _stopBgRtdbListeners() {
  _bgRecentSub?.cancel();
  _bgCongestionSub?.cancel();
  _bgRecentSub     = null;
  _bgCongestionSub = null;
  _bgRecentReady   = false;
  _bgCongReady     = false;
  debugPrint('[TrackingBG] ✓ RTDB listeners stopped');
}

// ── Background RTDB: announcements/recent ────────────────────────────────────

void _onBgRecentData(dynamic raw) async {
  if (raw == null) { _bgRecentReady = true; return; }

  final items = _bgToList(raw);
  debugPrint('[TrackingBG] RTDB/recent: ${items.length} item(s)  ready=$_bgRecentReady');

  // Load persisted timestamps on first snapshot
  if (!_bgRecentReady) {
    try {
      final prefs   = await SharedPreferences.getInstance();
      final annJson = prefs.getString(_bgKeySeenAnn);
      if (annJson != null) {
        final decoded = jsonDecode(annJson) as Map<String, dynamic>;
        for (final e in decoded.entries) {
          final dt = DateTime.tryParse(e.value as String);
          if (dt != null) _bgSeenAnnTimes[e.key] = dt;
        }
      }
    } catch (e) {
      debugPrint('[TrackingBG] RTDB prefs load error: $e');
    }

    bool changed = false;
    for (final item in items) {
      try {
        final ann  = RtdbAnnouncement.fromJson(Map<String, dynamic>.from(item));
        final last = _bgSeenAnnTimes[ann.id];
        if (last != null && ann.updatedAt.isAfter(last)) {
          debugPrint('[TrackingBG] RTDB/recent INIT ⚡ changed while killed → ${ann.trainNumber}');
          _bgSeenAnnTimes[ann.id] = ann.updatedAt;
          _showBgAnnouncement(ann);
          changed = true;
        } else {
          _bgSeenAnnTimes.putIfAbsent(ann.id, () => ann.updatedAt);
        }
      } catch (e) {
        debugPrint('[TrackingBG] RTDB/recent parse error (init): $e');
      }
    }
    _bgRecentReady = true;
    if (changed) _saveBgAnnTimes();
    return;
  }

  // Live update
  bool changed = false;
  for (final item in items) {
    try {
      final ann  = RtdbAnnouncement.fromJson(Map<String, dynamic>.from(item));
      final last = _bgSeenAnnTimes[ann.id];
      if (last == null || ann.updatedAt.isAfter(last)) {
        debugPrint('[TrackingBG] RTDB/recent LIVE ⚡ → ${ann.trainNumber}');
        _bgSeenAnnTimes[ann.id] = ann.updatedAt;
        _showBgAnnouncement(ann);
        changed = true;
      }
    } catch (e) {
      debugPrint('[TrackingBG] RTDB/recent parse error (live): $e');
    }
  }
  if (changed) _saveBgAnnTimes();
}

// ── Background RTDB: announcements/congestion ─────────────────────────────────

void _onBgCongestionData(dynamic raw) async {
  if (raw == null) { _bgCongReady = true; return; }

  try {
    final cong = RtdbCongestion.fromJson(Map<String, dynamic>.from(raw as Map));

    if (!_bgCongReady) {
      try {
        final prefs   = await SharedPreferences.getInstance();
        final congStr = prefs.getString(_bgKeyCongTime);
        if (congStr != null) _bgLastCongTime = DateTime.tryParse(congStr);
      } catch (_) {}

      if (_bgLastCongTime != null && cong.updatedAt.isAfter(_bgLastCongTime!)) {
        debugPrint('[TrackingBG] RTDB/cong INIT ⚡ changed while killed → ${cong.zoneId}');
        _bgLastCongTime = cong.updatedAt;
        _showBgCongestion(cong);
        _saveBgCongTime();
      } else {
        _bgLastCongTime ??= cong.updatedAt;
      }
      _bgCongReady = true;
      return;
    }

    if (_bgLastCongTime == null || cong.updatedAt.isAfter(_bgLastCongTime!)) {
      debugPrint('[TrackingBG] RTDB/cong LIVE ⚡ → ${cong.zoneId}');
      _bgLastCongTime = cong.updatedAt;
      _showBgCongestion(cong);
      _saveBgCongTime();
    }
  } catch (e) {
    debugPrint('[TrackingBG] RTDB/cong parse error: $e');
  }
}

// ── Background RTDB: show local notifications ─────────────────────────────────

void _showBgAnnouncement(RtdbAnnouncement ann) {
  if (_bgLocalNotif == null) return;
  final notifId = ann.id.hashCode.abs() % 90000 + 10000; // same formula as main isolate
  debugPrint('[TrackingBG] Showing announcement notification: ${ann.trainNumber}  notifId=$notifId');
  _bgLocalNotif!.show(
    notifId,
    '${ann.trainNumber} ${ann.trainName}',
    ann.summaryMessage,
    NotificationDetails(
      android: AndroidNotificationDetails(
        'suraksha_alerts_v2', 'Suraksha Alerts',
        channelDescription: 'Live railway alerts and announcements',
        importance: Importance.high,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
        largeIcon: const DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
        styleInformation: BigTextStyleInformation(ann.summaryMessage),
        enableVibration: true,
      ),
    ),
    // Same JSON payload format as NotificationService.showRtdbAnnouncement
    // so that _handleRtdbTap() in the main isolate correctly navigates + highlights
    payload: jsonEncode({
      'source':  'rtdb_announcement',
      'id':      ann.id,
      'notifId': notifId,
    }),
  );
}

void _showBgCongestion(RtdbCongestion cong) {
  if (_bgLocalNotif == null) return;
  const notifId = 88888; // same fixed ID as main isolate so it replaces itself
  debugPrint('[TrackingBG] Showing congestion notification: ${cong.zoneId}  notifId=$notifId');
  _bgLocalNotif!.show(
    notifId,
    'Congestion Alert: ${cong.zoneId}',
    '${cong.zoneId} overcrowded with ${cong.peopleCount} people',
    NotificationDetails(
      android: AndroidNotificationDetails(
        'suraksha_alerts_v2', 'Suraksha Alerts',
        channelDescription: 'Live railway alerts and announcements',
        importance: Importance.high,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
        largeIcon: const DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
        styleInformation: BigTextStyleInformation(
          '${cong.zoneId} overcrowded with ${cong.peopleCount} people',
        ),
        enableVibration: true,
      ),
    ),
    payload: jsonEncode({
      'source':  'rtdb_congestion',
      'id':      cong.alertId,
      'notifId': notifId,
    }),
  );
}

// ── Background RTDB: SharedPreferences persistence ────────────────────────────

Future<void> _saveBgAnnTimes() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _bgKeySeenAnn,
      jsonEncode(_bgSeenAnnTimes.map((k, v) => MapEntry(k, v.toIso8601String()))),
    );
  } catch (_) {}
}

Future<void> _saveBgCongTime() async {
  try {
    if (_bgLastCongTime == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_bgKeyCongTime, _bgLastCongTime!.toIso8601String());
  } catch (_) {}
}

// ── Background RTDB: list normalizer (mirrors FirebaseRtdbService._toList) ────

List<Map<dynamic, dynamic>> _bgToList(dynamic value) {
  final out = <Map<dynamic, dynamic>>[];
  if (value is List) {
    for (final v in value) { if (v is Map) out.add(v); }
  } else if (value is Map) {
    for (final v in value.values) { if (v is Map) out.add(v); }
  }
  return out;
}

// ── iOS background callback (top-level, @pragma required) ────────────────────

@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();
  return true;
}

// ── Background service entry point ────────────────────────────────────────────
//
// Runs inside a separate Dart isolate managed by flutter_background_service.
// Must be a top-level function annotated with @pragma('vm:entry-point').

@pragma('vm:entry-point')
void trackingServiceEntryPoint(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();

  Timer? periodicTimer;

  // ── 1. Init local notifications + Firebase RTDB listeners ───────────────
  //
  // Done first so notifications are ready before any data arrives.
  // These keep working even after the app is removed from recent apps because
  // this isolate runs as an Android foreground service (stopWithTask=false).

  await _initBgLocalNotifications();
  await _startBgRtdbListeners();

  // ── 2. Start a continuous GPS position stream ────────────────────────────

  void startPositionStream() {
    _bgPositionSub?.cancel();
    _bgPositionSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 0,
      ),
    ).listen(
      (Position pos) {
        _bgLatestPosition = pos;
        debugPrint('[TrackingBG] GPS update: ${pos.latitude}, ${pos.longitude}');
      },
      onError: (Object e) {
        debugPrint('[TrackingBG] GPS stream error: $e');
      },
    );
  }

  // ── 3. 10-second timer that POSTs the latest position ───────────────────
  //
  // onCaptured fires with the exact lat/lng used in each POST, so the main
  // isolate's AppBar display always matches what was actually sent — not a
  // newer GPS fix that arrived after the last tick.

  void onCaptured(double lat, double lng) {
    service.invoke('locationUpdate', {'latitude': lat, 'longitude': lng});
  }

  void startTimer(String phoneNumber) {
    periodicTimer?.cancel();
    _postTrackingUpdate(phoneNumber, onCaptured: onCaptured);
    periodicTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _postTrackingUpdate(phoneNumber, onCaptured: onCaptured),
    );
    debugPrint('[TrackingBG] Timer started for $phoneNumber');
  }

  // ── 4. Begin GPS stream + read stored phone to kick off the timer ─────────

  startPositionStream();

  final prefs       = await SharedPreferences.getInstance();
  final storedPhone = prefs.getString(_prefKeyPhone) ?? '';
  if (storedPhone.isNotEmpty) {
    startTimer(storedPhone);
  }

  // ── 5. React to phone-number updates from the main isolate ───────────────

  service.on('updatePhone').listen((event) {
    final phone = event?['phoneNumber'] as String? ?? '';
    if (phone.isNotEmpty) {
      startTimer(phone);
    }
  });

  // ── 6. Stop command from the main isolate (triggered by logout) ───────────

  service.on('stop').listen((_) {
    periodicTimer?.cancel();
    periodicTimer     = null;
    _bgPositionSub?.cancel();
    _bgPositionSub    = null;
    _bgLatestPosition = null;
    _stopBgRtdbListeners();   // cancel RTDB listeners on logout
    service.stopSelf();
    debugPrint('[TrackingBG] Service stopped');
  });
}

// ── Core tracking POST ────────────────────────────────────────────────────────
//
// Reads [_bgLatestPosition] (updated continuously by the stream) and POSTs to
// the tracking API.  Falls back to a one-shot getCurrentPosition() only when
// the stream has not yet fired (i.e. on the very first call after service
// startup, before the first stream event arrives).
//
// Parameters sent exactly as required:
//   phoneNumber  – logged-in user
//   latitude     – live GPS latitude
//   longitude    – live GPS longitude
//   platform     – always ""
//
// [onCaptured], if given, fires with the exact lat/lng used in this request —
// callers use it to mirror the *sent* coordinate into the UI, so the AppBar
// never shows a value newer/different than what was actually posted.

Future<void> _postTrackingUpdate(
  String phoneNumber, {
  void Function(double lat, double lng)? onCaptured,
}) async {
  try {
    // Use the stream-updated position; fall back to one-shot on first tick
    final bool usedStream = _bgLatestPosition != null;
    final Position position = _bgLatestPosition ??
        await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 15),
        );
    onCaptured?.call(position.latitude, position.longitude);

    final requestBody = {
      'phoneNumber': phoneNumber,
      'latitude':    position.latitude,
      'longitude':   position.longitude,
      'platform':    '',
    };

    debugPrint('── TRACKING API ────────────────────────────');
    debugPrint('[TRACKING] URL       : $_trackingUrl');
    debugPrint('[TRACKING] Method    : POST');
    debugPrint('[TRACKING] GPS source: ${usedStream ? 'stream (live)' : 'one-shot fallback'}');
    debugPrint('[TRACKING] lat       : ${position.latitude}');
    debugPrint('[TRACKING] lng       : ${position.longitude}');
    debugPrint('[TRACKING] accuracy  : ${position.accuracy.toStringAsFixed(1)} m');
    debugPrint('[TRACKING] Request   : ${jsonEncode(requestBody)}');

    // Retry once within this tick for transient network/DNS blips (e.g.
    // "Failed host lookup" while switching towers/Wi-Fi) instead of dropping
    // the update. Kept short (10s timeout, 2s backoff) so a retry can't
    // realistically stack into the next 10s tick.
    const retryDelays = [Duration(seconds: 2)];
    for (int attempt = 0; ; attempt++) {
      try {
        final response = await http
            .post(
              Uri.parse(_trackingUrl),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode(requestBody),
            )
            .timeout(const Duration(seconds: 10));

        debugPrint('[TRACKING] Status    : ${response.statusCode}');
        debugPrint('[TRACKING] Response  : ${response.body}');
        if (response.statusCode == 200 || response.statusCode == 201) {
          debugPrint('[TRACKING] ✓ Location posted successfully');
        } else {
          debugPrint('[TRACKING] ✗ Unexpected status ${response.statusCode}');
        }
        debugPrint('────────────────────────────────────────────');
        break;
      } catch (e) {
        if (attempt >= retryDelays.length) rethrow;
        debugPrint('[TRACKING] ✗ Attempt ${attempt + 1} failed ($e) — '
            'retrying in ${retryDelays[attempt].inSeconds}s');
        await Future.delayed(retryDelays[attempt]);
      }
    }
  } catch (e) {
    debugPrint('── TRACKING API ERROR ──────────────────────');
    debugPrint('[TRACKING] URL  : $_trackingUrl');
    debugPrint('[TRACKING] ✗ Error type : ${e.runtimeType}');
    debugPrint('[TRACKING] ✗ Error      : $e');
    debugPrint('[TRACKING] Will auto-resume on the next 10s tick once the network recovers');
    debugPrint('────────────────────────────────────────────');
  }
}

// ── Live location value for UI display (e.g. AppBar) ──────────────────────────
//
// Immutable holder for the latest known coordinate, exposed via
// [TrackingService.liveLocation] so any widget can watch it with a
// ValueListenableBuilder without pulling in the full tracking machinery.

class LiveLocation {
  final double latitude;
  final double longitude;
  const LiveLocation(this.latitude, this.longitude);
}

// ── TrackingService singleton (called from the main isolate) ──────────────────

class TrackingService {
  TrackingService._();
  static final TrackingService instance = TrackingService._();

  /// Latest GPS fix, updated in real time from either the debug-mode
  /// main-isolate stream or (via a 'locationUpdate' event) the background
  /// service isolate. Watch with ValueListenableBuilder for live UI display.
  final ValueNotifier<LiveLocation?> liveLocation =
      ValueNotifier<LiveLocation?>(null);
  bool _bgLocationListenerAttached = false;

  // ── Debug-mode main-isolate tracking (only used when kDebugMode == true) ──
  // In debug builds, flutter_background_service is not configured (it creates
  // a second Flutter engine that breaks DevTools). Instead, we run the same
  // 10-second timer + GPS stream directly in the main isolate.
  StreamSubscription<Position>? _debugPositionSub;
  Timer? _debugTimer;

  // ── One-time initialization ───────────────────────────────────────────────
  //
  // Call once from main() before runApp().
  // Configures the Android foreground service and iOS background handler.

  static Future<void> initialize() async {
    // flutter_background_service spawns a second Flutter engine, which conflicts
    // with the Dart Development Service (DDS) used by `flutter run` for DevTools.
    // Skip service configuration in debug mode — startTracking() is also a no-op
    // in debug, so location is simply not tracked during development.
    if (kDebugMode) {
      print('[TrackingService] Debug mode — background service skipped');
      return;
    }

    final service = FlutterBackgroundService();
    await service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart:                         trackingServiceEntryPoint,
        autoStart:                       false,
        isForegroundMode:                true,
        notificationChannelId:           'suraksha_tracking_channel',
        initialNotificationTitle:        'SurakshaAI Voice',
        initialNotificationContent:      'Location tracking is active',
        foregroundServiceNotificationId: 901,
      ),
      iosConfiguration: IosConfiguration(
        autoStart:    false,
        onForeground: trackingServiceEntryPoint,
        onBackground: onIosBackground,
      ),
    );
    debugPrint('[TrackingService] Initialized');
  }

  // ── Start tracking ────────────────────────────────────────────────────────
  //
  // Called after successful login (OTP verify) and on splash auto-login.
  // Safe to call multiple times — only one service instance ever runs.

  Future<void> startTracking(String phoneNumber) async {
    if (phoneNumber.isEmpty) return;

    debugPrint('──────────────────────────────────────────────');
    debugPrint('[TRACKING] startTracking() — phone: $phoneNumber');

    if (kDebugMode) {
      // Debug mode: run tracking in the main isolate (no background service).
      // Background service is skipped in debug to avoid DDS conflicts.
      debugPrint('[TRACKING] Debug mode — using main-isolate tracker');
      await _startDebugTracking(phoneNumber);
      return;
    }

    // Release mode: use the Android foreground service / iOS background handler.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKeyPhone, phoneNumber);
    debugPrint('[TRACKING] Phone persisted to SharedPreferences');

    final service   = FlutterBackgroundService();
    final isRunning = await service.isRunning();
    debugPrint('[TRACKING] Background service already running: $isRunning');

    if (!_bgLocationListenerAttached) {
      _bgLocationListenerAttached = true;
      service.on('locationUpdate').listen((event) {
        final lat = (event?['latitude'] as num?)?.toDouble();
        final lng = (event?['longitude'] as num?)?.toDouble();
        if (lat != null && lng != null) {
          liveLocation.value = LiveLocation(lat, lng);
        }
      });
    }

    if (isRunning) {
      service.invoke('updatePhone', {'phoneNumber': phoneNumber});
      debugPrint('[TRACKING] ✓ Sent updatePhone event to background isolate');
    } else {
      await service.startService();
      debugPrint('[TRACKING] ✓ Background service started');
    }
    debugPrint('──────────────────────────────────────────────');
  }

  // ── Debug-mode main-isolate tracking implementation ───────────────────────

  Future<void> _startDebugTracking(String phoneNumber) async {
    // Cancel any previous debug tracking session
    _debugPositionSub?.cancel();
    _debugTimer?.cancel();
    _debugPositionSub = null;
    _debugTimer       = null;

    debugPrint('[TRACKING] Starting GPS stream in main isolate ...');

    // Mirror what the background isolate does: keep a live GPS stream so
    // _bgLatestPosition is always fresh when the 1-min timer fires.
    _debugPositionSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy:       LocationAccuracy.high,
        distanceFilter: 0,
      ),
    ).listen(
      (Position pos) {
        _bgLatestPosition = pos;
        debugPrint('[TRACKING] GPS update — lat:${pos.latitude}  lng:${pos.longitude}  acc:${pos.accuracy.toStringAsFixed(1)}m');
      },
      onError: (Object e) {
        debugPrint('[TRACKING] GPS stream error: $e');
      },
    );

    debugPrint('[TRACKING] ✓ GPS stream attached');
    debugPrint('[TRACKING] Firing immediate tracking POST ...');

    // onCaptured mirrors the exact lat/lng used in each POST into the AppBar,
    // so the header always matches what was actually sent — not a newer GPS
    // fix that arrived after the tick.
    void onCaptured(double lat, double lng) {
      liveLocation.value = LiveLocation(lat, lng);
    }

    // Fire immediately, then every 10 seconds — same cadence as background service
    await _postTrackingUpdate(phoneNumber, onCaptured: onCaptured);

    _debugTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      debugPrint('[TRACKING] Timer tick — posting tracking update');
      _postTrackingUpdate(phoneNumber, onCaptured: onCaptured);
    });

    debugPrint('[TRACKING] ✓ 10-second timer started');
    debugPrint('──────────────────────────────────────────────');
  }

  // ── Logout + stop tracking ────────────────────────────────────────────────
  //
  // MUST be called BEFORE auth.logout() so that the phone number is still
  // available for the logout API call.
  //
  // Order:
  //   1. POST /api/logout-user  (notify backend)
  //   2. Send 'stop' to the background service isolate (cancels timer + stream)
  //   3. Remove the stored phone number from SharedPreferences

  Future<void> logoutAndStop(String phoneNumber) async {
    debugPrint('──────────────────────────────────────────────');
    debugPrint('[TRACKING] logoutAndStop() — phone: $phoneNumber');

    // 1. Logout API
    await _callLogoutApi(phoneNumber);

    if (kDebugMode) {
      // Debug mode: cancel main-isolate timer and GPS stream
      _debugTimer?.cancel();
      _debugPositionSub?.cancel();
      _debugTimer       = null;
      _debugPositionSub = null;
      _bgLatestPosition = null;
      debugPrint('[TRACKING] ✓ Debug tracker stopped (timer + GPS stream cancelled)');
      debugPrint('──────────────────────────────────────────────');
      return;
    }

    // Release mode: stop the background service
    final service   = FlutterBackgroundService();
    final isRunning = await service.isRunning();
    debugPrint('[TRACKING] Background service running: $isRunning');
    if (isRunning) {
      service.invoke('stop');
      await Future.delayed(const Duration(milliseconds: 400));
      debugPrint('[TRACKING] ✓ Background service stopped');
    }

    // 3. Clear phone number so a future restart doesn't auto-resume tracking
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefKeyPhone);
    debugPrint('[TRACKING] ✓ Phone cleared from SharedPreferences');
    debugPrint('[TRACKING] logoutAndStop complete for $phoneNumber');
    debugPrint('──────────────────────────────────────────────');
  }

  // ── Private: call logout API ──────────────────────────────────────────────

  Future<void> _callLogoutApi(String phoneNumber) async {
    final requestBody = {'phoneNumber': phoneNumber};

    debugPrint('── LOGOUT API ──────────────────────────────');
    debugPrint('[TRACKING] URL     : $_logoutUrl');
    debugPrint('[TRACKING] Method  : POST');
    debugPrint('[TRACKING] Request : ${jsonEncode(requestBody)}');

    try {
      final response = await http
          .post(
            Uri.parse(_logoutUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(requestBody),
          )
          .timeout(const Duration(seconds: 30));

      debugPrint('[TRACKING] Status  : ${response.statusCode}');
      debugPrint('[TRACKING] Response: ${response.body}');
      if (response.statusCode == 200 || response.statusCode == 201) {
        debugPrint('[TRACKING] ✓ Logout API success');
      } else {
        debugPrint('[TRACKING] ✗ Logout API unexpected status ${response.statusCode}');
      }
      debugPrint('────────────────────────────────────────────');
    } catch (e) {
      debugPrint('── LOGOUT API ERROR ────────────────────────');
      debugPrint('[TRACKING] URL        : $_logoutUrl');
      debugPrint('[TRACKING] ✗ Error type: ${e.runtimeType}');
      debugPrint('[TRACKING] ✗ Error     : $e');
      debugPrint('────────────────────────────────────────────');
    }
  }
}
