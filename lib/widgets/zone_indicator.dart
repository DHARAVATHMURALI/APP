// lib/widgets/zone_indicator.dart
//
// Compact AppBar chip showing the current zone and Bluetooth connection state.
//
// States:
//   No binding   →  grey pill   "— No Zone —"
//   Bound, BT off/disconnected  →  red pill    "PF 1 ✗"
//   Bound, BT connected         →  green pill  "PF 1 ●"
//
// Tapping it navigates to SpeakerSetupScreen.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/bluetooth_provider.dart';
import '../theme/app_theme.dart';

class ZoneIndicator extends StatelessWidget {
  const ZoneIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<BluetoothProvider>(
      builder: (context, bt, _) {
        final Color bgColor;
        final Color textColor;
        final Widget statusDot;

        if (!bt.hasBound) {
          bgColor = AppColors.darkSurface;
          textColor = AppColors.textTertiary;
          statusDot = const Icon(Icons.link_off,
              color: AppColors.textTertiary, size: 13);
        } else if (bt.isConnected) {
          bgColor = AppColors.playGreen.withValues(alpha: 0.15);
          textColor = AppColors.playGreen;
          statusDot = Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: AppColors.playGreen,
              shape: BoxShape.circle,
            ),
          );
        } else {
          bgColor = AppColors.priorityHigh.withValues(alpha: 0.12);
          textColor = AppColors.priorityHigh;
          statusDot = const Icon(Icons.bluetooth_disabled,
              color: AppColors.priorityHigh, size: 13);
        }

        return GestureDetector(
          onTap: () => Navigator.pushNamed(context, '/speaker-setup'),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            margin: const EdgeInsets.symmetric(vertical: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: bt.hasBound
                    ? (bt.isConnected ? AppColors.playGreen : AppColors.priorityHigh)
                    : AppColors.divider,
                width: 1.2,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.speaker, size: 13, color: AppColors.textSecondary),
                const SizedBox(width: 5),
                Text(
                  bt.zoneBadge,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(width: 5),
                statusDot,
              ],
            ),
          ),
        );
      },
    );
  }
}

// ── Larger zone card for feed header ─────────────────────────────────────────

class ZoneStatusCard extends StatelessWidget {
  const ZoneStatusCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<BluetoothProvider>(
      builder: (context, bt, _) {
        if (!bt.hasBound) return const SizedBox.shrink();

        final connected = bt.isConnected;
        return GestureDetector(
          onTap: () => Navigator.pushNamed(context, '/speaker-setup'),
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: connected
                  ? AppColors.playGreen.withValues(alpha: 0.07)
                  : AppColors.priorityHigh.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: connected
                    ? AppColors.playGreen.withValues(alpha: 0.4)
                    : AppColors.priorityHigh.withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  bt.binding!.zone.icon,
                  color: connected ? AppColors.playGreen : AppColors.priorityHigh,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        bt.zoneFullName,
                        style: TextStyle(
                          color: connected
                              ? AppColors.playGreen
                              : AppColors.priorityHigh,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        connected
                            ? '${bt.binding!.deviceName} — Speaker ready'
                            : '${bt.binding!.deviceName} — Not connected',
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: connected
                        ? AppColors.playGreen
                        : AppColors.priorityHigh,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.chevron_right,
                    color: AppColors.textTertiary, size: 16),
              ],
            ),
          ),
        );
      },
    );
  }
}
