// lib/services/firebase_rtdb_service.dart
//
// Manages Firebase Realtime Database listeners for live announcements and
// congestion alerts. Design constraints:
//
//   • Listeners START only after user logs in (called from FeedScreen.initState).
//   • Listeners STOP on logout (called from FeedScreen.dispose / logout).
//   • First snapshot on connect is treated as initialisation — no notification
//     is fired UNLESS the data changed while the app was killed (detected via
//     SharedPreferences timestamp persistence).
//   • Subsequent onValue events fire only when Firebase detects a real change,
//     so we simply compare updatedAt to the last-seen time.
//   • Notification payload is minimal: just {source, id, notifId} so that the
//     tap handler can navigate to /feed and highlight the matching card without
//     carrying the full document in the OS notification tray.
//
// App-state coverage:
//   Foreground  → stream fires  → local notification shown immediately
//   Background  → Dart isolate still running, stream fires, local notification
//                 appears in the system tray
//   Killed      → stream not running; on next launch FeedScreen restarts the
//                 listeners; first-snapshot comparison with persisted timestamps
//                 detects missed updates and fires a notification at open time
//   Tap (any)   → NotificationService routes to /feed + highlights the card

import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/rtdb_models.dart';
import 'notification_service.dart';

class FirebaseRtdbService {
  static final FirebaseRtdbService instance = FirebaseRtdbService._();
  factory FirebaseRtdbService() => instance;
  FirebaseRtdbService._();

  static const _dbUrl =
      'https://tridemobility-default-rtdb.asia-southeast1.firebasedatabase.app';

  // SharedPreferences keys for killed-state recovery
  static const _keySeenAnn = 'rtdb_seen_ann_v1';
  static const _keyCongTime = 'rtdb_seen_cong_v1';

  StreamSubscription<DatabaseEvent>? _recentSub;
  StreamSubscription<DatabaseEvent>? _congestionSub;

  // In-memory dedup state
  final Map<String, DateTime> _seenAnnTimes = {}; // id → updatedAt
  DateTime? _lastCongTime;
  int? _lastCongCount; // secondary dedup for when updatedAt doesn't change

  // True after the first onValue event per path (skips notification on reconnect)
  bool _recentReady = false;
  bool _congReady = false;

  bool _active = false;

  FirebaseDatabase get _db => FirebaseDatabase.instanceFor(
        app: Firebase.app(),
        databaseURL: _dbUrl,
      );

  // ── Public lifecycle ───────────────────────────────────────────────────────

  /// Start listeners. Safe to call multiple times — idempotent.
  Future<void> startListening() async {
    if (_active) {
      debugPrint('[ FB - RTDB] startListening() called but already active — skipped');
      return;
    }
    _active = true;

    debugPrint('──────────────────────────────────────────────');
    debugPrint('[ FB - RTDB] startListening() — initializing');
    debugPrint('[ FB - RTDB] DB URL : $_dbUrl');
    debugPrint('[ FB - RTDB] Path 1 : announcements/recent');
    debugPrint('[ FB - RTDB] Path 2 : announcements/congestion');

    debugPrint('[ FB - RTDB] Loading persisted timestamps from SharedPreferences ...');
    await _loadPersistedTimes();
    debugPrint('[ FB - RTDB] Persisted ann times : ${_seenAnnTimes.length} entries');
    debugPrint('[ FB - RTDB] Persisted cong time : ${_lastCongTime?.toIso8601String() ?? 'none'}');

    debugPrint('[ FB - RTDB] Attaching listener → announcements/recent');
    _listenRecent();

    debugPrint('[ FB - RTDB] Attaching listener → announcements/congestion');
    _listenCongestion();

    debugPrint('[ FB - RTDB] ✓ Both listeners attached — waiting for first snapshot');
    debugPrint('──────────────────────────────────────────────');
  }

  /// Stop listeners and reset state. Call on logout or app dispose.
  void stopListening() {
    debugPrint('[ FB - RTDB] stopListening() — cancelling subscriptions');
    _recentSub?.cancel();
    _congestionSub?.cancel();
    _recentSub     = null;
    _congestionSub = null;
    _recentReady   = false;
    _congReady     = false;
    _lastCongCount = null;
    _active        = false;
    debugPrint('[ FB - RTDB] ✓ Listeners stopped and state reset');
  }

  // ── SharedPreferences persistence (killed-state recovery) ─────────────────

  Future<void> _loadPersistedTimes() async {
    try {
      final prefs   = await SharedPreferences.getInstance();
      final annJson = prefs.getString(_keySeenAnn);
      if (annJson != null) {
        final raw = jsonDecode(annJson) as Map<String, dynamic>;
        for (final e in raw.entries) {
          final dt = DateTime.tryParse(e.value as String);
          if (dt != null) {
            _seenAnnTimes[e.key] = dt;
            debugPrint('[ FB - RTDB PREFS]   ann ${e.key} → ${e.value}');
          }
        }
      } else {
        debugPrint('[ FB - RTDB PREFS] No persisted ann times (first install or cleared)');
      }
      final congStr = prefs.getString(_keyCongTime);
      if (congStr != null) {
        _lastCongTime = DateTime.tryParse(congStr);
        debugPrint('[ FB - RTDB PREFS] cong last seen: $congStr');
      } else {
        debugPrint('[ FB - RTDB PREFS] No persisted cong time');
      }
    } catch (e) {
      debugPrint('[ FB - RTDB PREFS] Load error: $e');
    }
  }

  Future<void> _saveAnnTimes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _keySeenAnn,
        jsonEncode(_seenAnnTimes.map((k, v) => MapEntry(k, v.toIso8601String()))),
      );
    } catch (_) {}
  }

  Future<void> _saveCongTime() async {
    try {
      if (_lastCongTime == null) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyCongTime, _lastCongTime!.toIso8601String());
    } catch (_) {}
  }

  // ── announcements/recent ───────────────────────────────────────────────────

  void _listenRecent() {
    const path = 'announcements/recent';
    debugPrint('[ FB - RTDB] Subscribing to: $_dbUrl/$path');
    _recentSub = _db.ref(path).onValue.listen(
      (event) {
        debugPrint('[ FB - RTDB] ← Snapshot received from: $path');
        _onRecentData(event.snapshot.value);
      },
      onError: (Object e) => debugPrint('[ FB - RTDB] ✗ Error on $path: $e'),
    );
  }

  void _onRecentData(dynamic raw) {
    if (raw == null) {
      debugPrint('[ FB - RTDB/recent] Snapshot is null — path empty or no data');
      _recentReady = true;
      return;
    }
    final items = _toList(raw);
    debugPrint('[ FB - RTDB/recent] Snapshot has ${items.length} item(s)  (ready=$_recentReady)');

    if (!_recentReady) {
      // First snapshot: compare against persisted times.
      bool anyChanged = false;
      for (final item in items) {
        try {
          final ann  = RtdbAnnouncement.fromJson(Map<String, dynamic>.from(item));
          final last = _seenAnnTimes[ann.id];
          debugPrint('[ FB - RTDB/recent] INIT  id=${ann.id}  train=${ann.trainNumber}  updatedAt=${ann.updatedAt.toIso8601String()}  lastSeen=${last?.toIso8601String() ?? 'none'}');
          if (last != null && ann.updatedAt.isAfter(last)) {
            debugPrint('[ FB - RTDB/recent] ⚡ Changed while killed → triggering notification');
            _seenAnnTimes[ann.id] = ann.updatedAt;
            _triggerAnnouncement(ann);
            anyChanged = true;
          } else {
            _seenAnnTimes.putIfAbsent(ann.id, () => ann.updatedAt);
            debugPrint('[ FB - RTDB/recent] ✓ No change — recorded baseline');
          }
        } catch (e) {
          debugPrint('[ FB - RTDB/recent] ✗ Parse error (init): $e  raw=$item');
        }
      }
      _recentReady = true;
      if (anyChanged) _saveAnnTimes();
      debugPrint('[ FB - RTDB/recent] ✓ Init snapshot processed — ${items.length} items, anyChanged=$anyChanged');
      return;
    }

    // Live update
    debugPrint('[ FB - RTDB/recent] Live update received');
    bool changed = false;
    for (final item in items) {
      try {
        final ann  = RtdbAnnouncement.fromJson(Map<String, dynamic>.from(item));
        final last = _seenAnnTimes[ann.id];
        debugPrint('[ FB - RTDB/recent] LIVE  id=${ann.id}  train=${ann.trainNumber}  updatedAt=${ann.updatedAt.toIso8601String()}  lastSeen=${last?.toIso8601String() ?? 'none'}');
        if (last == null || ann.updatedAt.isAfter(last)) {
          debugPrint('[ FB - RTDB/recent] ⚡ New/updated → triggering notification');
          _seenAnnTimes[ann.id] = ann.updatedAt;
          _triggerAnnouncement(ann);
          changed = true;
        } else {
          debugPrint('[ FB - RTDB/recent] ✓ Not newer — skipped');
        }
      } catch (e) {
        debugPrint('[ FB - RTDB/recent] ✗ Parse error (live): $e  raw=$item');
      }
    }
    if (changed) _saveAnnTimes();
  }

  void _triggerAnnouncement(RtdbAnnouncement ann) {
    debugPrint('[ FB - RTDB/recent] → Triggering announcement:');
    debugPrint('  id       : ${ann.id}');
    debugPrint('  train    : ${ann.trainNumber} ${ann.trainName}');
    debugPrint('  station  : ${ann.stationCode}');
    debugPrint('  type     : ${ann.primaryTypeLabel}');
    debugPrint('  summary  : ${ann.summaryMessage}');
    NotificationService.instance.showRtdbAnnouncement(
      id:    ann.id,
      title: '${ann.trainNumber} ${ann.trainName}',
      body:  ann.summaryMessage,
    ).catchError((Object e) {
      debugPrint('[ FB - RTDB/recent] ✗ showRtdbAnnouncement error: $e');
    });
  }

  // ── announcements/congestion ───────────────────────────────────────────────

  void _listenCongestion() {
    const path = 'announcements/congestion';
    debugPrint('[ FB - RTDB] Subscribing to: $_dbUrl/$path');
    _congestionSub = _db.ref(path).onValue.listen(
      (event) {
        debugPrint('[ FB - RTDB] ← Snapshot received from: $path');
        _onCongestionData(event.snapshot.value);
      },
      onError: (Object e) => debugPrint('[ FB - RTDB] ✗ Error on $path: $e'),
    );
  }

  void _onCongestionData(dynamic raw) {
    if (raw == null) {
      debugPrint('[ FB - RTDB/congestion] Snapshot is null — path empty or no data');
      _congReady = true;
      return;
    }
    debugPrint('[ FB - RTDB/congestion] Snapshot received  (ready=$_congReady)');
    try {
      final cong = RtdbCongestion.fromJson(Map<String, dynamic>.from(raw as Map));
      debugPrint('[ FB - RTDB/congestion] alertId=${cong.alertId}  zone=${cong.zoneId}  count=${cong.peopleCount}  updatedAt=${cong.updatedAt.toIso8601String()}');

      if (!_congReady) {
        debugPrint('[ FB - RTDB/congestion] INIT  lastSeen=${_lastCongTime?.toIso8601String() ?? 'none'}  lastCount=$_lastCongCount');
        if (_lastCongTime != null && cong.updatedAt.isAfter(_lastCongTime!)) {
          debugPrint('[ FB - RTDB/congestion] ⚡ Changed while killed → triggering notification');
          _lastCongTime = cong.updatedAt;
          _lastCongCount = cong.peopleCount;
          _triggerCongestion(cong);
          _saveCongTime();
        } else {
          // Record baseline — always save so killed-state detection works next session
          _lastCongTime ??= cong.updatedAt;
          _lastCongCount = cong.peopleCount;
          _saveCongTime();
          debugPrint('[ FB - RTDB/congestion] ✓ No change — recorded baseline and saved');
        }
        _congReady = true;
        debugPrint('[ FB - RTDB/congestion] ✓ Init snapshot processed — zone: ${cong.zoneId}');
        return;
      }

      // Live update — trigger if updatedAt changed OR peopleCount changed
      // (backend may update count without bumping updatedAt)
      final timeChanged  = _lastCongTime == null || cong.updatedAt.isAfter(_lastCongTime!);
      final countChanged = _lastCongCount != cong.peopleCount;
      debugPrint('[ FB - RTDB/congestion] Live update  lastSeen=${_lastCongTime?.toIso8601String() ?? 'none'}  lastCount=$_lastCongCount  timeChanged=$timeChanged  countChanged=$countChanged');
      if (timeChanged || countChanged) {
        debugPrint('[ FB - RTDB/congestion] ⚡ Data changed → triggering notification');
        _lastCongTime  = cong.updatedAt;
        _lastCongCount = cong.peopleCount;
        _triggerCongestion(cong);
        _saveCongTime();
      } else {
        debugPrint('[ FB - RTDB/congestion] ✓ No change — skipped');
      }
    } catch (e) {
      debugPrint('[ FB - RTDB/congestion] ✗ Parse error: $e  raw=$raw');
    }
  }

  void _triggerCongestion(RtdbCongestion cong) {
    debugPrint('[ FB - RTDB/congestion] → Triggering congestion alert:');
    debugPrint('  alertId : ${cong.alertId}');
    debugPrint('  zone    : ${cong.zoneId}');
    debugPrint('  count   : ${cong.peopleCount}');
    debugPrint('  updated : ${cong.updatedAt.toIso8601String()}');
    NotificationService.instance.showRtdbCongestion(
      id:    cong.alertId,
      title: 'Congestion Alert: ${cong.zoneId}',
      body:  '${cong.zoneId} overcrowded with ${cong.peopleCount} people',
    ).catchError((Object e) {
      debugPrint('[ FB - RTDB/congestion] ✗ showRtdbCongestion error: $e');
    });
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  /// Firebase arrays arrive as `Map<int, dynamic>` when stored as JSON arrays,
  /// or as `List` depending on SDK version. Normalise to List<Map>.
  List<Map<dynamic, dynamic>> _toList(dynamic value) {
    final out = <Map<dynamic, dynamic>>[];
    if (value is List) {
      for (final v in value) {
        if (v is Map) out.add(v);
      }
    } else if (value is Map) {
      for (final v in value.values) {
        if (v is Map) out.add(v);
      }
    }
    return out;
  }
}
