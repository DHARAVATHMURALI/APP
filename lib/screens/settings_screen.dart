// lib/screens/settings_screen.dart
//
// Admin settings screen — Suraksha Voice:
//   0. ZONE & SPEAKER  — Bluetooth speaker binding shortcut
//   1. DEMO MODE       — load / clear demo data
//   2. PLAYBACK        — auto-play toggle
//   3. AUDIO OUTPUT    — AUX / Phone Speaker / Bluetooth
//   4. SERVER CONFIG   — server URL + API key (persisted), test connection, save

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/announcement_provider.dart';
import '../providers/audio_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/bluetooth_provider.dart';
import '../services/tracking_service.dart';
import '../theme/app_theme.dart';

String _audioModeSubtitle(AudioOutputMode mode) {
  switch (mode) {
    case AudioOutputMode.aux:
      return 'Route audio via AUX cable / wired headset to PA system';
    case AudioOutputMode.phoneSpeaker:
      return 'Play through the phone\'s built-in speaker';
    case AudioOutputMode.bluetooth:
      return 'Route to the bound Bluetooth PA speaker';
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _urlController = TextEditingController();
  final _keyController = TextEditingController();
  bool _obscureKey = true;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsProvider>();
    _urlController.text = settings.serverUrl;
    _keyController.text = settings.apiKey;
  }

  @override
  void dispose() {
    _urlController.dispose();
    _keyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final bt = context.watch<BluetoothProvider>();
    final auth = context.watch<AuthProvider>();
    final announcements = context.read<AnnouncementProvider>();
    final audio = context.read<AudioProvider>();

    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.admin_panel_settings, color: AppColors.railBlue, size: 22),
            SizedBox(width: 8),
            Text('Admin Settings'),
          ],
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [

          // ── 0. Zone & Speaker Binding ─────────────────────────────────────
          const _SectionHeader(title: 'ZONE & SPEAKER BINDING'),
          const SizedBox(height: 8),
          _SettingsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      bt.hasBound ? bt.binding!.zone.icon : Icons.bluetooth_disabled,
                      color: bt.isConnected
                          ? AppColors.playGreen
                          : AppColors.textSecondary,
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            bt.hasBound ? bt.zoneFullName : 'No Zone Assigned',
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            bt.hasBound
                                ? (bt.isConnected
                                    ? '${bt.binding!.deviceName} — Connected ●'
                                    : '${bt.binding!.deviceName} — Not connected ✗')
                                : 'Tap below to bind a Bluetooth speaker',
                            style: TextStyle(
                              color: bt.isConnected
                                  ? AppColors.playGreen
                                  : AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.railBlueDark,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.bluetooth, size: 18),
                    label: Text(
                      bt.hasBound ? 'Edit Speaker Binding' : 'Set Up Zone Speaker',
                      style: const TextStyle(
                          fontWeight: FontWeight.w900, fontSize: 14),
                    ),
                    onPressed: () =>
                        Navigator.pushNamed(context, '/speaker-setup'),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // ── 1. Data Management ─────────────────────────────────────────
          const _SectionHeader(title: 'DATA MANAGEMENT'),
          const SizedBox(height: 8),
          _SettingsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Fetch latest announcements from the server or clear the current queue.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.railBlue,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.cloud_download),
                    label: const Text(
                      'Fetch from Server',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                    ),
                    onPressed: () {
                      final api = settings.apiService;
                      if (api != null) {
                        announcements.fetchFromServer(api);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Fetching announcements from server...'),
                          ),
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textSecondary,
                      side: const BorderSide(color: AppColors.divider),
                    ),
                    icon: const Icon(Icons.delete_sweep, size: 18),
                    label: const Text('Clear Queue'),
                    onPressed: () {
                      audio.stop();
                      announcements.clearAll();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Queue cleared.')),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // ── 2. Playback Mode ─────────────────────────────────────────────
          const _SectionHeader(title: 'PLAYBACK MODE'),
          const SizedBox(height: 8),
          _SettingsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'AUTO: plays the next announcement automatically after the current one ends.\n'
                  'MANUAL: you tap PLAY on each card.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _ModeButton(
                        label: 'AUTO PLAY',
                        icon: Icons.play_circle_filled,
                        active: settings.autoPlay,
                        activeColor: AppColors.playGreen,
                        onTap: () {
                          if (!settings.autoPlay) settings.toggleAutoPlay();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ModeButton(
                        label: 'MANUAL',
                        icon: Icons.touch_app,
                        active: !settings.autoPlay,
                        activeColor: AppColors.railBlue,
                        onTap: () {
                          if (settings.autoPlay) settings.toggleAutoPlay();
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // ── 3. Audio Output ──────────────────────────────────────────────
          const _SectionHeader(title: 'AUDIO OUTPUT MODE'),
          const SizedBox(height: 8),
          _SettingsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Select how audio is routed to the PA speaker.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 8),
                ...AudioOutputMode.values.map((mode) => _RadioTile<AudioOutputMode>(
                  title: mode.displayName,
                  subtitle: _audioModeSubtitle(mode),
                  leadingIcon: mode.icon,
                  value: mode,
                  groupValue: settings.audioMode,
                  onChanged: (v) async {
                    if (v != null) {
                      final ok = await settings.setAudioMode(v);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(ok
                              ? '✓ Audio routed to ${v.displayName}'
                              : '⚠ Routing request sent (device may not support it)'),
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    }
                  },
                )),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // ── 4. Server Configuration ──────────────────────────────────────
          const _SectionHeader(title: 'SERVER CONFIGURATION'),
          const SizedBox(height: 8),
          _SettingsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Connect to your backend REST API. '
                  'The app will fetch announcements from the server and fall back to demo data if unreachable.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 14),

                // Server URL
                TextField(
                  controller: _urlController,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Server URL',
                    hintText: 'https://your-server.com',
                    prefixIcon: Icon(Icons.link, color: AppColors.textSecondary),
                  ),
                  style: const TextStyle(color: AppColors.textPrimary),
                  onChanged: (_) => settings.clearConnectionStatus(),
                ),
                const SizedBox(height: 12),

                // API Key
                TextField(
                  controller: _keyController,
                  obscureText: _obscureKey,
                  decoration: InputDecoration(
                    labelText: 'API Key / Bearer Token',
                    hintText: 'Enter your bearer token',
                    prefixIcon: const Icon(Icons.vpn_key,
                        color: AppColors.textSecondary),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureKey
                            ? Icons.visibility_off
                            : Icons.visibility,
                        color: AppColors.textSecondary,
                        size: 20,
                      ),
                      onPressed: () =>
                          setState(() => _obscureKey = !_obscureKey),
                    ),
                  ),
                  style: const TextStyle(color: AppColors.textPrimary),
                  onChanged: (_) => settings.clearConnectionStatus(),
                ),

                const SizedBox(height: 16),

                // Connection status indicator
                if (settings.connectionStatus != null)
                  _ConnectionStatusBadge(status: settings.connectionStatus!),

                const SizedBox(height: 12),

                // Test Connection
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.railBlue,
                      side: const BorderSide(color: AppColors.railBlue),
                    ),
                    icon: settings.connectionStatus == 'testing'
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              color: AppColors.railBlue,
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(Icons.wifi_find, size: 18),
                    label: const Text('Test Connection'),
                    onPressed: settings.connectionStatus == 'testing'
                        ? null
                        : () {
                            // Save current inputs first
                            settings.saveServerConfig(
                              serverUrl: _urlController.text,
                              apiKey: _keyController.text,
                            );
                            settings.testConnection();
                          },
                  ),
                ),

                const SizedBox(height: 10),

                // Save Settings
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.railBlue,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.save),
                    label: const Text(
                      'SAVE SETTINGS',
                      style: TextStyle(
                          fontWeight: FontWeight.w900, fontSize: 16),
                    ),
                    onPressed: () async {
                      await settings.saveServerConfig(
                        serverUrl: _urlController.text,
                        apiKey: _keyController.text,
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('✓ Settings saved.')),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          // ── 5. Account / Session ──────────────────────────────────────
          const SizedBox(height: 20),
          const _SectionHeader(title: 'ACCOUNT'),
          const SizedBox(height: 8),
          _SettingsCard(
            child: auth.isLoggedIn
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.account_circle,
                              color: AppColors.playGreen, size: 32),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  auth.user?.name ?? 'Staff User',
                                  style: const TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  auth.user?.mobile ?? '',
                                  style: const TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.priorityHigh,
                            side: const BorderSide(
                                color: AppColors.priorityHigh),
                          ),
                          icon: const Icon(Icons.logout, size: 18),
                          label: const Text('Logout'),
                          onPressed: () async {
                            final phone = auth.user?.mobile ?? '';
                            // 1. Call logout API + stop background tracking
                            await TrackingService.instance.logoutAndStop(phone);
                            // 2. Clear local session
                            await auth.logout();
                            if (!context.mounted) return;
                            Navigator.pushNamedAndRemoveUntil(
                              context, '/login', (_) => false);
                          },
                        ),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Not logged in — running in demo mode.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.railBlue,
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.login, size: 18),
                          label: const Text('Login with WhatsApp OTP'),
                          onPressed: () =>
                              Navigator.pushNamed(context, '/login'),
                        ),
                      ),
                    ],
                  ),
          ),

          const SizedBox(height: 32),
        ],
      ),
    );
  }
}

// ── Connection status badge ─────────────────────────────────────────────────

class _ConnectionStatusBadge extends StatelessWidget {
  final String status; // 'testing', 'ok', 'fail'
  const _ConnectionStatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    final IconData icon;
    final String label;

    switch (status) {
      case 'ok':
        bg = const Color(0xFF0D2E15);
        fg = AppColors.playGreen;
        icon = Icons.check_circle;
        label = 'Connected — server is reachable';
      case 'fail':
        bg = AppColors.priorityHighContainer;
        fg = AppColors.priorityHigh;
        icon = Icons.error_outline;
        label = 'Connection failed — check URL and token';
      default:
        bg = const Color(0xFF1A1A2E);
        fg = AppColors.railBlue;
        icon = Icons.sync;
        label = 'Testing connection…';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icon, color: fg, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: fg, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Mode button ─────────────────────────────────────────────────────────────

class _ModeButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final Color activeColor;
  final VoidCallback onTap;

  const _ModeButton({
    required this.label,
    required this.icon,
    required this.active,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: active ? activeColor.withValues(alpha: 0.15) : AppColors.darkBackground,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active ? activeColor : AppColors.divider,
            width: 1.5,
          ),
        ),
        child: Column(
          children: [
            Icon(icon,
                color: active ? activeColor : AppColors.textSecondary,
                size: 24),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                color: active ? activeColor : AppColors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Helper widgets ──────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        title,
        style: const TextStyle(
          color: AppColors.railBlue,
          fontSize: 11,
          fontWeight: FontWeight.w900,
          letterSpacing: 1.5,
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  final Widget child;
  const _SettingsCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.darkSurface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: child,
    );
  }
}

class _RadioTile<T> extends StatelessWidget {
  final String title;
  final String subtitle;
  final T value;
  final T groupValue;
  final ValueChanged<T?> onChanged;
  final IconData? leadingIcon;

  const _RadioTile({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.groupValue,
    required this.onChanged,
    this.leadingIcon,
  });

  @override
  Widget build(BuildContext context) {
    final isSelected = value == groupValue;
    return InkWell(
      onTap: () => onChanged(value),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Radio<T>(
              value: value,
              groupValue: groupValue,
              onChanged: onChanged,
              activeColor: AppColors.railBlue,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            if (leadingIcon != null) ...[
              Icon(
                leadingIcon,
                size: 20,
                color: isSelected ? AppColors.railBlue : AppColors.textSecondary,
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: isSelected
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                      fontSize: 14,
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.normal,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
