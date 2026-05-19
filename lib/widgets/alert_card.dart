import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/congestion_alert.dart';
import '../models/train_announcement.dart';
import '../providers/audio_provider.dart';
import '../theme/app_theme.dart';

class AlertCard extends StatefulWidget {
  final CongestionAlert alert;

  const AlertCard({
    super.key,
    required this.alert,
  });

  @override
  State<AlertCard> createState() => _AlertCardState();
}

class _AlertCardState extends State<AlertCard> {
  late String _selectedLang;

  @override
  void initState() {
    super.initState();
    final langs = widget.alert.availableLanguages;
    _selectedLang = langs.contains(defaultLang)
        ? defaultLang
        : (langs.isNotEmpty ? langs.first : defaultLang);
  }

  @override
  Widget build(BuildContext context) {
    final audio = context.watch<AudioProvider>();
    final playable = widget.alert.toPlayableAnnouncement();
    final isPlayingThisAlert =
        audio.isCurrentlyPlaying(playable.id, AnnouncementType.general);
    final content = widget.alert.getContent(lang: _selectedLang);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.darkSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isPlayingThisAlert ? AppColors.playGreen : AppColors.divider,
          width: isPlayingThisAlert ? 2.0 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.railBlueDark,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    widget.alert.stationId,
                    style: const TextStyle(
                      color: AppColors.railBlueLight,
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.warning_amber_rounded,
                    color: AppColors.priorityHigh, size: 18),
                const SizedBox(width: 4),
                const Text(
                  'ALERT',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                Row(
                  children: [
                    const Icon(Icons.calendar_today,
                        color: AppColors.textSecondary, size: 12),
                    const SizedBox(width: 3),
                    Text(
                      DateFormat('dd MMM').format(widget.alert.updatedAt),
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              widget.alert.alertId,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 10),
            const Divider(height: 1, color: AppColors.divider),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: widget.alert.availableLanguages.map((lang) {
                final isSelected = lang == _selectedLang;
                return GestureDetector(
                  onTap: () => setState(() => _selectedLang = lang),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.railBlue
                          : AppColors.darkBackground,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isSelected ? AppColors.railBlue : AppColors.divider,
                        width: 1.5,
                      ),
                    ),
                    child: Text(
                      langDisplayNames[lang] ?? lang.toUpperCase(),
                      style: TextStyle(
                        color: isSelected ? Colors.white : AppColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            if (content != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.darkBackground,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.divider),
                ),
                child: Text(
                  content.textMsg,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    height: 1.6,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            SizedBox(
              height: 52,
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isPlayingThisAlert
                      ? AppColors.playGreen.withValues(alpha: 0.75)
                      : AppColors.playGreen,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: Icon(
                  isPlayingThisAlert ? Icons.graphic_eq : Icons.play_arrow,
                  size: 22,
                ),
                label: Text(
                  isPlayingThisAlert ? 'PLAYING' : 'PLAY',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
                onPressed: content == null
                    ? null
                    : () {
                        audio.play(
                          playable,
                          AnnouncementType.general,
                          lang: _selectedLang,
                        );
                      },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
