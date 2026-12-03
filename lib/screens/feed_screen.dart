// lib/screens/feed_screen.dart
//
// Main announcement feed — "Suraksha Voice"
//
// RTDB lifecycle:
//   initState  → FirebaseRtdbService.startListening() (login-gated via FeedScreen only mounting after login)
//   dispose    → FirebaseRtdbService.stopListening()  (covers logout + app pop)
//
// Notification highlight + scroll:
//   NotificationProvider.highlightCard() sets the glow on the matching card.
//   This screen listens to NotificationProvider and scrolls the highlighted
//   card into view using Scrollable.ensureVisible on its GlobalKey.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../providers/announcement_provider.dart';
import '../providers/alert_provider.dart';
import '../providers/audio_provider.dart';
import '../providers/notification_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/bluetooth_provider.dart';
import '../services/firebase_rtdb_service.dart';
import '../services/notification_service.dart';
import '../services/announcement_playback_service.dart';
import '../services/tracking_service.dart';
import '../models/train_announcement.dart';
import '../theme/app_theme.dart';
import '../widgets/announcement_card.dart';
import '../widgets/alert_card.dart';
import '../widgets/app_bottom_nav_bar.dart';
import '../widgets/audio_player_bar.dart';
import '../widgets/zone_indicator.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  int _selectedBottomNavIndex = 1;

  // ── Providers (cached to avoid repeated context.read) ─────────────────────
  late AudioProvider _audioProvider;
  late AnnouncementProvider _announcementProvider;
  late SettingsProvider _settingsProvider;
  late BluetoothProvider _btProvider;
  late AlertProvider _alertProvider;

  // ── NotificationProvider listener (safe add/remove) ───────────────────────
  NotificationProvider? _notifProvider;

  // ── Scroll support ────────────────────────────────────────────────────────
  final ScrollController _scrollController = ScrollController();

  /// GlobalKey per visible card — keyed by the same string used in highlightCard.
  /// Key format:   announcement id   →  the announcement card
  ///               "alert_<id>"      →  the alert card
  final Map<String, GlobalKey> _cardKeys = {};

  GlobalKey _keyFor(String id) => _cardKeys.putIfAbsent(id, () => GlobalKey());

  // ── Init guard ────────────────────────────────────────────────────────────
  bool _didInit = false;

  // ── Lifecycle ──────────────────────────────────────────────────────────────

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    _audioProvider = context.read<AudioProvider>();
    _announcementProvider = context.read<AnnouncementProvider>();
    _settingsProvider = context.read<SettingsProvider>();
    _btProvider = context.read<BluetoothProvider>();
    _alertProvider = context.read<AlertProvider>();

    // Audio auto-play listener
    _audioProvider.addListener(_onAudioStateChanged);

    // NotificationProvider — safe add (guard against duplicate adds)
    final np = context.read<NotificationProvider>();
    if (np != _notifProvider) {
      _notifProvider?.removeListener(_onHighlightChanged);
      _notifProvider = np;
      _notifProvider!.addListener(_onHighlightChanged);
    }

    if (!_didInit) {
      _didInit = true;
      SchedulerBinding.instance.addPostFrameCallback((_) async {
        final auth = context.read<AuthProvider>();
        final api = _settingsProvider.apiService;
        if (api != null && auth.isLoggedIn) {
          NotificationService.instance.configureDeviceRegistration(
            api: api,
            authToken: auth.token,
            userId: auth.userId,
            mobile: auth.user?.mobile,
          );
        }
        // Fetch both REST APIs and wait for both to complete before highlighting.
        // This ensures the announcement/alert card exists in the list when the
        // glow fires — notification tap sets a pending highlight that is consumed below.
        await _fetchAll();
        if (!mounted) return;
        // Consume any pending notification highlight now that cards are loaded.
        NotificationService.instance.consumePendingHighlight(
          context.read<NotificationProvider>(),
        );
        // Start RTDB live listeners now that the user is logged in.
        FirebaseRtdbService.instance.startListening().catchError((Object e) {
          debugPrint('RTDB: startListening error: $e');
        });
        // Ask Android to exempt this app from battery optimisation so the
        // background service keeps running after the app is swiped away.
        // Skipped in debug (no background service in debug mode).
        // Android remembers the user's choice — this is a no-op on all
        // subsequent opens once the user has tapped Allow.
        _requestBatteryOptimizationExemption();
      });
    }
  }

  @override
  void dispose() {
    _audioProvider.removeListener(_onAudioStateChanged);
    _notifProvider?.removeListener(_onHighlightChanged);
    _scrollController.dispose();
    // Stop RTDB listeners — covers both logout and normal route pop
    FirebaseRtdbService.instance.stopListening();
    super.dispose();
  }

  // ── Battery optimisation exemption ────────────────────────────────────────

  Future<void> _requestBatteryOptimizationExemption() async {
    if (kDebugMode) return;
    final status = await Permission.ignoreBatteryOptimizations.status;
    if (!status.isGranted) {
      await Permission.ignoreBatteryOptimizations.request();
    }
  }

  // ── Data fetching ──────────────────────────────────────────────────────────

  Future<void> _fetchAll() async {
    final api = _settingsProvider.apiService;
    if (api == null) return;
    await Future.wait([
      _announcementProvider.fetchFromServer(api),
      _alertProvider.fetchFromServer(api),
    ]);
  }

  // ── Audio auto-play ────────────────────────────────────────────────────────

  void _onAudioStateChanged() {
    if (!_settingsProvider.autoPlay) return;
    if (_audioProvider.state != PlaybackState.ended) return;

    final currentId = _audioProvider.currentTrain?.id;
    if (currentId == null) return;

    final next = _announcementProvider.nextAfter(currentId);
    if (next != null) {
      Future.delayed(const Duration(milliseconds: 400), () {
        if (!mounted) return;
        _playWithBtCheck(next, next.defaultType);
      });
    }
  }

  // ── BT-aware playback ──────────────────────────────────────────────────────

  void _playWithBtCheck(
    TrainAnnouncementResponse train,
    AnnouncementType type, [
    String lang = 'eng',
  ]) {
    playAnnouncementWithBluetoothCheck(
      context: context,
      audio: _audioProvider,
      bluetooth: _btProvider,
      train: train,
      type: type,
      language: lang,
    );
  }

  // ── Notification highlight + scroll ───────────────────────────────────────

  void _onHighlightChanged() {
    final id = _notifProvider?.highlightedId;
    final type = _notifProvider?.highlightedType;
    if (id == null || type == null) return;

    // Schedule scroll after the current frame so the card widget is built
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToCard(id, type);
    });
  }

  void _scrollToCard(String id, String type) {
    final mapKey = type == 'alert' ? 'alert_$id' : id;
    final key = _cardKeys[mapKey];
    final ctx = key?.currentContext;

    if (ctx != null) {
      // Card is in the viewport (built by ListView.builder) — scroll precisely
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
        alignment: 0.15, // show card near the top quarter of the screen
      );
    } else {
      // Card is off-screen (not yet built) — scroll to approximate position
      // then retry ensureVisible after the card builds
      _scrollToApprox(id, type);
    }
  }

  void _scrollToApprox(String id, String type) {
    if (!_scrollController.hasClients) return;

    final announcements = _announcementProvider.announcements;
    final alerts = _alertProvider.alerts;

    // Compute the approximate pixel offset of the target card.
    // Slot 0: ZoneStatusCard ≈ 130 px
    // Slot 1: _QueueHeader   ≈  50 px
    // Slots 2..n: AnnouncementCards ≈ 230 px each
    // Slot n+1: _AlertsHeader       ≈  50 px  (only if alerts non-empty)
    // Slots n+2..m: AlertCards      ≈ 220 px each
    double offset = 0;

    if (type == 'announcement') {
      final idx = announcements.indexWhere((a) => a.id == id);
      if (idx < 0) return;
      offset = 130 + 50 + idx * 230.0;
    } else {
      // Match by alertId (business key) — same as the notification payload ID.
      final idx = alerts.indexWhere((a) => a.alertId == id);
      if (idx < 0) return;
      offset = 130 + 50 + announcements.length * 230.0 + 50 + idx * 220.0;
    }

    final mapKey = type == 'alert' ? 'alert_$id' : id;
    _scrollAndEnsureVisible(targetOffset: offset, mapKey: mapKey);
  }

  void _showCrowdAlertStatus() {
    final alerts = _alertProvider.alerts;
    if (alerts.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('No crowd alerts'),
            duration: Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }

    final firstAlert = alerts.first;
    _notifProvider?.highlightCard(firstAlert.alertId, 'alert');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scrollToCard(firstAlert.alertId, 'alert');
    });
  }

  /// Progressively scrolls toward [targetOffset], retrying until the card is
  /// built by ListView.builder and [Scrollable.ensureVisible] can be called.
  ///
  /// Why retries are needed: ListView.builder only builds visible items.
  /// On the first render the scroll extent only covers the visible cards, so
  /// [animateTo] clamps short of the target. Each retry scrolls to the new
  /// (larger) maxScrollExtent, causing Flutter to build more items and grow
  /// the extent, until the target card is in the viewport.
  void _scrollAndEnsureVisible({
    required double targetOffset,
    required String mapKey,
    int attempt = 0,
  }) {
    if (!mounted || !_scrollController.hasClients) return;

    final maxExtent = _scrollController.position.maxScrollExtent;
    final scrollTo = targetOffset.clamp(0.0, maxExtent);

    _scrollController
        .animateTo(
      scrollTo,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
    )
        .then((_) {
      Future.delayed(const Duration(milliseconds: 150), () {
        if (!mounted) return;
        final ctx = _cardKeys[mapKey]?.currentContext;
        if (ctx != null) {
          // Card is now built — precise final scroll
          Scrollable.ensureVisible(
            // ignore: use_build_context_synchronously
            ctx,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
            alignment: 0.15,
          );
        } else if (attempt < 4) {
          // maxScrollExtent grew as more items were built — scroll further
          _scrollAndEnsureVisible(
            targetOffset: targetOffset,
            mapKey: mapKey,
            attempt: attempt + 1,
          );
        }
      });
    });
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();

    return Scaffold(
      backgroundColor: AppColors.darkBackground,

      // ── App Bar ────────────────────────────────────────────────────────────
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Row(
              children: [
                Icon(Icons.campaign, color: AppColors.railBlue, size: 24),
                SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'SurakshaAi Voice',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            // Live GPS coordinate — updates automatically as new fixes arrive
            // from TrackingService (foreground debug tracker or background service).
            ValueListenableBuilder<LiveLocation?>(
              valueListenable: TrackingService.instance.liveLocation,
              builder: (context, loc, _) {
                if (loc == null) return const SizedBox.shrink();
                return Text(
                  'Lat: ${loc.latitude.toStringAsFixed(5)}  Lng: ${loc.longitude.toStringAsFixed(5)}',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 10,
                  ),
                  overflow: TextOverflow.ellipsis,
                );
              },
            ),
          ],
        ),
        actions: [
          // const ZoneIndicator(),
          // const SizedBox(width: 2),
          // _AutoPlayToggle(
          //   autoPlay: settings.autoPlay,
          //   onToggle: () => settings.toggleAutoPlay(),
          // ),
          // const SizedBox(width: 2),
          Consumer<AnnouncementProvider>(
            builder: (context, provider, _) => IconButton(
              icon: provider.isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          color: AppColors.textPrimary, strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh, color: AppColors.textPrimary),
              tooltip: 'Reload',
              style: IconButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(40, 48),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: provider.isLoading ? null : _fetchAll,
            ),
          ),
          Consumer<AlertProvider>(
            builder: (context, provider, _) {
              if (provider.alerts.isEmpty) return const SizedBox.shrink();
              return IconButton(
                tooltip: 'Show crowd alert',
                onPressed: _showCrowdAlertStatus,
                style: IconButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(40, 48),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(
                  Icons.notifications,
                  color: AppColors.priorityHigh,
                ),
              );
            },
          ),
          Consumer<AnnouncementProvider>(
            builder: (context, provider, _) {
              if (provider
                  .announcementsForPlatforms(settings.selectedPlatforms)
                  .isEmpty) {
                return const SizedBox.shrink();
              }
              return IconButton(
                icon: const Icon(Icons.settings, color: AppColors.textPrimary),
                tooltip: 'Platform settings',
                style: IconButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(40, 48),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () =>
                    Navigator.pushNamed(context, '/platform-settings'),
              );
            },
          ),
        ],
      ),

      // ── Body ───────────────────────────────────────────────────────────────
      body: Consumer<AnnouncementProvider>(
        builder: (context, provider, _) {
          final errorBanner = provider.fetchError != null
              ? _ErrorBanner(message: provider.fetchError!)
              : null;

          final announcements =
              provider.announcementsForPlatforms(settings.selectedPlatforms);
          final alerts = context.watch<AlertProvider>().alerts;

          if (announcements.isEmpty && alerts.isEmpty) {
            if (provider.isLoading) {
              return const Center(
                  child: CircularProgressIndicator(color: AppColors.railBlue));
            }
            return Column(
              children: [
                const ZoneStatusCard(),
                if (errorBanner != null) errorBanner,
                Expanded(child: _EmptyState(onReload: _fetchAll)),
              ],
            );
          }

          // Total item count for ListView.builder
          final int extra =
              (errorBanner != null ? 1 : 0) + (alerts.isNotEmpty ? 1 : 0);
          final int total = 2 + announcements.length + extra + alerts.length;

          return RefreshIndicator(
            color: AppColors.railBlue,
            backgroundColor: AppColors.darkSurface,
            onRefresh: () async {
              final api = settings.apiService;
              if (api == null) return;
              final alertProvider = _alertProvider; // captured before await
              await provider.fetchFromServer(api);
              await alertProvider.fetchFromServer(api);
            },
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              itemCount: total,
              itemBuilder: (context, index) {
                // ── Slot 0: Zone status card ─────────────────────────────
                if (index == 0) return const ZoneStatusCard();

                int offset = 1;

                // ── Optional error banner ────────────────────────────────
                if (errorBanner != null) {
                  if (index == 1) return errorBanner;
                  offset = 2;
                }

                // ── Queue header ─────────────────────────────────────────
                if (index == offset) {
                  return _QueueHeader(count: announcements.length);
                }

                // ── Announcement cards ───────────────────────────────────
                final annStart = offset + 1;
                final annEnd = annStart + announcements.length;
                if (index >= annStart && index < annEnd) {
                  final train = announcements[index - annStart];
                  return _BtAwareAnnouncementCard(
                    key: _keyFor(train.id),
                    train: train,
                    onPlay: _playWithBtCheck,
                  );
                }

                int cur = annEnd;

                // ── Alerts header ────────────────────────────────────────
                if (alerts.isNotEmpty && index == cur) {
                  return const _AlertsHeader();
                }
                if (alerts.isNotEmpty) cur += 1;

                // ── Alert cards ──────────────────────────────────────────
                final alertIndex = index - cur;
                if (alertIndex >= 0 && alertIndex < alerts.length) {
                  final alert = alerts[alertIndex];
                  // Key uses alertId (business key) to match RTDB notification payloads.
                  return AlertCard(
                    key: _keyFor('alert_${alert.alertId}'),
                    alert: alert,
                  );
                }

                return const SizedBox.shrink();
              },
            ),
          );
        },
      ),

      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AudioPlayerBar(),
          AppBottomNavBar(
            selectedIndex: _selectedBottomNavIndex,
            onItemSelected: (index) {
              if (index == 2) {
                Navigator.pushNamed(context, '/my-space');
              } else if (index == 0) {
                Navigator.pushNamed(context, '/search');
              } else {
                setState(() => _selectedBottomNavIndex = index);
              }
            },
          ),
        ],
      ),
    );
  }
}

// ── BT-aware wrapper around AnnouncementCard ──────────────────────────────────

class _BtAwareAnnouncementCard extends StatelessWidget {
  final TrainAnnouncementResponse train;
  final void Function(TrainAnnouncementResponse, AnnouncementType, [String])
      onPlay;

  const _BtAwareAnnouncementCard({
    super.key,
    required this.train,
    required this.onPlay,
  });

  @override
  Widget build(BuildContext context) {
    return AnnouncementCard(
      train: train,
      onPlayOverride: (t, type, lang) => onPlay(t, type, lang),
    );
  }
}

// ── Auto-play toggle ──────────────────────────────────────────────────────────

class _AutoPlayToggle extends StatelessWidget {
  final bool autoPlay;
  final VoidCallback onToggle;

  const _AutoPlayToggle({required this.autoPlay, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onToggle,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.symmetric(vertical: 10),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: autoPlay
              ? AppColors.playGreen.withValues(alpha: 0.2)
              : AppColors.darkSurface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: autoPlay ? AppColors.playGreen : AppColors.divider,
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              autoPlay ? Icons.play_circle_filled : Icons.play_circle_outline,
              color: autoPlay ? AppColors.playGreen : AppColors.textSecondary,
              size: 14,
            ),
            const SizedBox(width: 4),
            Text(
              autoPlay ? 'AUTO' : 'MAN',
              style: TextStyle(
                color: autoPlay ? AppColors.playGreen : AppColors.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Queue header ──────────────────────────────────────────────────────────────

class _QueueHeader extends StatelessWidget {
  final int count;
  const _QueueHeader({required this.count});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text(
            'ANNOUNCEMENT QUEUE',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.5,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.railBlueDark,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '$count pending',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}

class _AlertsHeader extends StatelessWidget {
  const _AlertsHeader();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Text(
        'ALERTS',
        style: TextStyle(
          color: AppColors.priorityHigh,
          fontSize: 11,
          fontWeight: FontWeight.w900,
          letterSpacing: 1.5,
        ),
      ),
    );
  }
}

// ── Error banner ──────────────────────────────────────────────────────────────

class _ErrorBanner extends StatelessWidget {
  final String message;
  const _ErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.priorityHighContainer,
        borderRadius: BorderRadius.circular(8),
        border:
            Border.all(color: AppColors.priorityHigh.withValues(alpha: 0.4)),
      ),
      child: const Row(
        children: [
          Icon(Icons.wifi_off, color: AppColors.priorityHigh, size: 16),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Server error — showing cached data. Pull down to retry.',
              style: TextStyle(color: AppColors.priorityHigh, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Empty state ───────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final VoidCallback onReload;
  const _EmptyState({required this.onReload});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.campaign_outlined,
                size: 72, color: AppColors.textSecondary),
            const SizedBox(height: 16),
            const Text(
              'No Announcements',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            const Text(
              'No announcements available.\n'
              'Pull down or tap below to refresh from server.',
              style: TextStyle(
                  color: AppColors.textSecondary, fontSize: 14, height: 1.6),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 28),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.railBlue,
                foregroundColor: Colors.white,
                minimumSize: const Size(200, 52),
              ),
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh from Server',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              onPressed: onReload,
            ),
          ],
        ),
      ),
    );
  }
}
