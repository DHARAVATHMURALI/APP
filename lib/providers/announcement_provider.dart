// lib/providers/announcement_provider.dart
//
// Manages the list of TrainAnnouncementResponse objects.
// Supports demo data, server fetch, and marking trains as done.

import 'package:flutter/foundation.dart';
import '../models/train_announcement.dart';
// Demo data commented out — now using live API
// import '../data/demo_data.dart';
import '../services/api_service.dart';
import '../utils/announcement_queue_details_parser.dart';

enum FetchStatus { idle, loading, success, error }

class AnnouncementProvider extends ChangeNotifier {
  List<TrainAnnouncementResponse> _all = [];
  FetchStatus _fetchStatus = FetchStatus.idle;
  String? _fetchError;
  bool _initialFetchDone = false;

  // ── Getters ───────────────────────────────────────────────────────────────

  /// Active (non-done) trains sorted: HIGH first, then by updatedAt desc.
  List<TrainAnnouncementResponse> get announcements {
    final active = _all.where((t) => !t.isDone).toList();
    active.sort((a, b) {
      final pCmp = b.priority.index.compareTo(a.priority.index);
      if (pCmp != 0) return pCmp;
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return active;
  }

  List<int> get availablePlatformNumbers {
    return announcements
        .map(platformNumberFor)
        .whereType<int>()
        .toSet()
        .toList()
      ..sort();
  }

  int? platformNumberFor(TrainAnnouncementResponse train) {
    final texts = <String?>[];
    for (final map in [
      train.platformChange,
      train.delay,
      train.departure,
      train.general,
      train.arrival,
    ]) {
      if (map != null) {
        texts.addAll(map.values.map((content) => content.textMsg));
      }
    }
    return AnnouncementQueueDetailsParser.parse(texts).platformNumber;
  }

  List<TrainAnnouncementResponse> announcementsForPlatforms(
    Set<int> platforms,
  ) {
    return announcements
        .where((train) => platforms.contains(platformNumberFor(train)))
        .toList();
  }

  int get pendingCount => announcements.length;
  FetchStatus get fetchStatus => _fetchStatus;
  String? get fetchError => _fetchError;
  bool get isLoading => _fetchStatus == FetchStatus.loading;
  bool get initialFetchDone => _initialFetchDone;

  // ── Init ──────────────────────────────────────────────────────────────────

  AnnouncementProvider() {
    // Demo data commented out — app now starts empty and fetches from API
    // _all = List.from(demoAnnouncements);
  }

  // ── Demo data (commented out — using live API) ─────────────────────────────

  void reloadDemoData() {
    // Demo data commented out — use refresh to fetch from API instead
    // _all = List.from(demoAnnouncements);
    // _fetchStatus = FetchStatus.idle;
    // _fetchError = null;
    // notifyListeners();
  }

  void clearAll() {
    _all = _all.map((t) => t.copyWith(isDone: true)).toList();
    notifyListeners();
  }

  // ── Server fetch ──────────────────────────────────────────────────────────

  /// Fetches announcements from the server using the provided ApiService.
  Future<void> fetchFromServer(ApiService api) async {
    debugPrint('[ANNOUNCEMENT PROVIDER] fetchFromServer() started');
    _fetchStatus = FetchStatus.loading;
    _fetchError = null;
    notifyListeners();

    try {
      final results = await api.fetchRecentAnnouncements();

      // Preserve isDone state for trains already in local list
      final doneIds = _all
          .where((t) => t.isDone)
          .map((t) => t.id)
          .toSet();

      _all = results.map((t) {
        return doneIds.contains(t.id) ? t.copyWith(isDone: true) : t;
      }).toList();

      _fetchStatus = FetchStatus.success;
      debugPrint('[ANNOUNCEMENT PROVIDER] ✓ Fetched ${results.length} announcement(s) — ${_all.where((t) => !t.isDone).length} active');
      for (final t in results) {
        debugPrint('  • [${t.id}] ${t.trainNumber} ${t.trainName} — priority:${t.priority.name}  updatedAt:${t.updatedAt}');
      }
    } catch (e) {
      _fetchStatus = FetchStatus.error;
      _fetchError = e.toString();
      debugPrint('[ANNOUNCEMENT PROVIDER] ✗ fetchFromServer error: $e');
    }

    _initialFetchDone = true;
    notifyListeners();
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  void markAsDone(String id) {
    _all = _all.map((t) => t.id == id ? t.copyWith(isDone: true) : t).toList();
    notifyListeners();
  }

  /// Returns the next non-done train after [currentId], or null if none.
  TrainAnnouncementResponse? nextAfter(String currentId) {
    final active = announcements;
    final idx = active.indexWhere((t) => t.id == currentId);
    if (idx >= 0 && idx + 1 < active.length) {
      return active[idx + 1];
    }
    return null;
  }
}
