// lib/widgets/audio_player_bar.dart
//
// Persistent bottom player bar — shown while audio is active.
// Uses AudioProvider.currentTrain + currentType instead of old Announcement.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/audio_provider.dart';
import '../theme/app_theme.dart';

class AudioPlayerBar extends StatelessWidget {
  const AudioPlayerBar({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AudioProvider>(
      builder: (context, audio, _) {
        if (audio.currentTrain == null) return const SizedBox.shrink();

        final train = audio.currentTrain!;
        final typeName = audio.currentType?.displayName ?? '';

        return AnimatedSlide(
          offset: audio.isActive ? Offset.zero : const Offset(0, 1),
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
          child: Container(
            color: AppColors.darkSurfaceVariant,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── Progress bar ───────────────────────────────────────────
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    thumbShape:
                        const RoundSliderThumbShape(enabledThumbRadius: 6),
                    overlayShape:
                        const RoundSliderOverlayShape(overlayRadius: 12),
                    activeTrackColor: AppColors.playGreen,
                    inactiveTrackColor: AppColors.divider,
                    thumbColor: AppColors.playGreen,
                    overlayColor: AppColors.playGreen.withValues(alpha: 0.2),
                  ),
                  child: Slider(
                    value: audio.progress,
                    onChanged: (v) => audio.seekTo(v),
                  ),
                ),

                // ── Controls row ───────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.only(left: 16, right: 8, bottom: 12),
                  child: Row(
                    children: [
                      // Train + type info
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Train ${train.trainNumber}',
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${train.stationCode} · $typeName',
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),

                      // Time display
                      Text(
                        '${audio.positionLabel} / ${audio.durationLabel}',
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(width: 4),

                      // Replay
                      IconButton(
                        onPressed: audio.replay,
                        icon: const Icon(Icons.replay,
                            color: AppColors.railBlue, size: 22),
                        tooltip: 'Replay',
                      ),

                      // Play / Pause
                      IconButton(
                        onPressed: audio.togglePlayPause,
                        icon: Icon(
                          audio.isPlaying ? Icons.pause : Icons.play_arrow,
                          color: AppColors.playGreen,
                          size: 32,
                        ),
                        tooltip: audio.isPlaying ? 'Pause' : 'Play',
                      ),

                      // Stop
                      IconButton(
                        onPressed: audio.stop,
                        icon: const Icon(Icons.stop,
                            color: AppColors.textSecondary, size: 22),
                        tooltip: 'Stop',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
