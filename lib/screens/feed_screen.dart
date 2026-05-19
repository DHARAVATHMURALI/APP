// lib/screens/feed_screen.dart
//
// Main announcement feed — "Suraksha Voice"
//   • AppBar: logo + zone indicator (live BT status) + AUTO/MANUAL + refresh + settings
//   • ZoneStatusCard: prominent zone+speaker status below AppBar
//   • AUTO-PLAY queue: when audio ends, plays next card automatically
//   • BT check before play: warns if bound speaker isn't connected

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';
import '../providers/announcement_provider.dart';
import '../providers/alert_provider.dart';
import '../providers/audio_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/bluetooth_provider.dart';
import '../models/train_announcement.dart';
import '../theme/app_theme.dart';
import '../widgets/announcement_card.dart';
import '../widgets/alert_card.dart';
import '../widgets/audio_player_bar.dart';
import '../widgets/zone_indicator.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  late AudioProvider _audioProvider;
  late AnnouncementProvider _announcementProvider;
  late SettingsProvider _settingsProvider;
  late BluetoothProvider _btProvider;
  late AlertProvider _alertProvider;
  bool _didInitialFetch = false;

  Future<void> _logout() async {
    await context.read<AuthProvider>().logout();
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/login', (_) => false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _audioProvider        = context.read<AudioProvider>();
    _announcementProvider = context.read<AnnouncementProvider>();
    _settingsProvider     = context.read<SettingsProvider>();
    _btProvider           = context.read<BluetoothProvider>();
    _alertProvider        = context.read<AlertProvider>();
    _audioProvider.addListener(_onAudioStateChanged);

    if (!_didInitialFetch) {
      _didInitialFetch = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _fetchAnnouncements();
      });
    }
  }

  void _fetchAnnouncements() {
    final api = _settingsProvider.apiService;
    if (api != null) {
      _announcementProvider.fetchFromServer(api);
      _alertProvider.fetchFromServer(api);
    }
  }

  @override
  void dispose() {
    _audioProvider.removeListener(_onAudioStateChanged);
    super.dispose();
  }

  /// Auto-play: when audio ends, move to next item if auto-play is ON.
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

  /// Play audio, routing to the bound BT speaker if available.
  /// Shows a non-blocking snackbar warning if the speaker isn't connected.
  void _playWithBtCheck(
    TrainAnnouncementResponse train,
    AnnouncementType type, [
    String lang = 'eng',
  ]) {
    // Route audio to bound BT speaker (async, non-blocking)
    _btProvider.routeAudioToBoundSpeaker().then((routed) {
      if (!mounted) return;
      if (_btProvider.hasBound && !_btProvider.isConnected) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.bluetooth_disabled,
                    color: Colors.white, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${_btProvider.binding!.deviceName} not connected. '
                    'Playing through default output.',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pushNamed(
                      context, '/speaker-setup'),
                  child: const Text('FIX',
                      style: TextStyle(color: AppColors.railBlueLight)),
                ),
              ],
            ),
            backgroundColor: AppColors.priorityHighContainer,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    });

    _audioProvider.play(train, type, lang: lang);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();

    return Scaffold(
      backgroundColor: AppColors.darkBackground,

      // ── App Bar ──────────────────────────────────────────────────────────
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.campaign, color: AppColors.railBlue, size: 24),
            SizedBox(width: 6),
            Flexible(
              child: Text(
                'Suraksha Voice',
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
        actions: [
          // Zone + BT status chip (tappable → speaker setup)
          const ZoneIndicator(),

          const SizedBox(width: 2),

          // AUTO / MANUAL toggle
          _AutoPlayToggle(
            autoPlay: settings.autoPlay,
            onToggle: () => settings.toggleAutoPlay(),
          ),

          const SizedBox(width: 2),

          // Refresh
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
              onPressed: provider.isLoading
                  ? null
                  : () {
                      final api = settings.apiService;
                      if (api != null) {
                        provider.fetchFromServer(api);
                      }
                    },
            ),
          ),

          PopupMenuButton<String>(
            tooltip: 'Menu',
            icon: const Icon(Icons.more_vert, color: AppColors.textSecondary),
            onSelected: (value) {
              if (value == 'settings') {
                Navigator.pushNamed(context, '/settings');
              } else if (value == 'logout') {
                _logout();
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem<String>(
                value: 'settings',
                child: Text('Settings'),
              ),
              PopupMenuItem<String>(
                value: 'logout',
                child: Text('Logout'),
              ),
            ],
          ),
        ],
      ),

      // ── Body ─────────────────────────────────────────────────────────────
      body: Consumer<AnnouncementProvider>(
        builder: (context, provider, _) {
          final errorBanner = (provider.fetchError != null)
              ? _ErrorBanner(message: provider.fetchError!)
              : null;

          final announcements = provider.announcements;
          final alerts = context.watch<AlertProvider>().alerts;

          if (announcements.isEmpty && alerts.isEmpty) {
            if (provider.isLoading) {
              return const Center(
                child: CircularProgressIndicator(color: AppColors.railBlue),
              );
            }
            return Column(
              children: [
                const ZoneStatusCard(),
                if (errorBanner != null) errorBanner,
                Expanded(child: _EmptyState(onReload: _fetchAnnouncements)),
              ],
            );
          }

          return RefreshIndicator(
            color: AppColors.railBlue,
            backgroundColor: AppColors.darkSurface,
            onRefresh: () async {
              final alertProvider = context.read<AlertProvider>();
              final api = settings.apiService;
              if (api != null) {
                await provider.fetchFromServer(api);
                await alertProvider.fetchFromServer(api);
              }
            },
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              itemCount: announcements.length +
                  alerts.length +
                  (errorBanner != null ? 3 : 2) +
                  (alerts.isNotEmpty ? 1 : 0),
              itemBuilder: (context, index) {
                // Slot 0: Zone status card
                if (index == 0) return const ZoneStatusCard();
                // Slot 1 (or 2 with error): queue header
                int offset = 1;
                if (errorBanner != null) {
                  if (index == 1) return errorBanner;
                  offset = 2;
                }
                if (index == offset) {
                  return _QueueHeader(count: announcements.length);
                }
                final announcementStart = offset + 1;
                final announcementEnd = announcementStart + announcements.length;
                if (index >= announcementStart && index < announcementEnd) {
                  final train = announcements[index - announcementStart];
                  // Pass the BT-aware play callback down through the card
                  return _BtAwareAnnouncementCard(
                    key: ValueKey(train.id),
                    train: train,
                    onPlay: _playWithBtCheck,
                  );
                }

                int current = announcementEnd;
                if (alerts.isNotEmpty && index == current) {
                  return const _AlertsHeader();
                }
                if (alerts.isNotEmpty) {
                  current += 1;
                }
                final alertIndex = index - current;
                if (alertIndex >= 0 && alertIndex < alerts.length) {
                  final alert = alerts[alertIndex];
                  return AlertCard(
                    key: ValueKey('alert_${alert.id}'),
                    alert: alert,
                  );
                }

                return const SizedBox.shrink();
              },
            ),
          );
        },
      ),

      bottomNavigationBar: const AudioPlayerBar(),
    );
  }
}

// ── BT-aware wrapper around AnnouncementCard ────────────────────────────────
// Overrides the card's PLAY button to use our BT check logic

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

// ── Auto-play toggle ────────────────────────────────────────────────────────

class _AutoPlayToggle extends StatelessWidget {
  final bool autoPlay;
  final VoidCallback onToggle;

  const _AutoPlayToggle({
    required this.autoPlay,
    required this.onToggle,
  });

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
              autoPlay
                  ? Icons.play_circle_filled
                  : Icons.play_circle_outline,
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

// ── Queue header ────────────────────────────────────────────────────────────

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

// ── Error banner ────────────────────────────────────────────────────────────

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
        border: Border.all(color: AppColors.priorityHigh.withValues(alpha: 0.4)),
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

// ── Empty state ─────────────────────────────────────────────────────────────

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
              'No announcements available.\nPull down or tap below to refresh from server.',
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
