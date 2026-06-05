import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/congestion_alert.dart';
import '../models/train_announcement.dart';
import '../providers/audio_provider.dart';
import '../providers/notification_provider.dart';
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

class _AlertCardState extends State<AlertCard>
    with SingleTickerProviderStateMixin {
  late String _selectedLang;

  late AnimationController _glowController;
  late Animation<double> _glowAnim;
  NotificationProvider? _notifProvider;

  @override
  void initState() {
    super.initState();
    final langs = widget.alert.availableLanguages;
    _selectedLang = langs.contains(defaultLang)
        ? defaultLang
        : (langs.isNotEmpty ? langs.first : defaultLang);

    _glowController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    // Fade in → hold → fade out
    _glowAnim = TweenSequence<double>([
      TweenSequenceItem(
          tween: Tween(begin: 0.0, end: 1.0)
              .chain(CurveTween(curve: Curves.easeOut)),
          weight: 20),
      TweenSequenceItem(
          tween: Tween(begin: 1.0, end: 1.0), weight: 40),
      TweenSequenceItem(
          tween: Tween(begin: 1.0, end: 0.0)
              .chain(CurveTween(curve: Curves.easeIn)),
          weight: 40),
    ]).animate(_glowController);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = context.read<NotificationProvider>();
    if (provider != _notifProvider) {
      _notifProvider?.removeListener(_onNotifChanged);
      _notifProvider = provider;
      _notifProvider!.addListener(_onNotifChanged);
    }
  }

  void _onNotifChanged() {
    // Use alertId (business key) — matches the ID sent in RTDB notification payloads.
    // alert.id is the MongoDB ObjectId which RTDB never sees.
    final isHighlighted = _notifProvider?.highlightedId == widget.alert.alertId &&
        _notifProvider?.highlightedType == 'alert';
    if (isHighlighted && !_glowController.isAnimating) {
      _glowController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _notifProvider?.removeListener(_onNotifChanged);
    _glowController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final audio = context.watch<AudioProvider>();
    final playable = widget.alert.toPlayableAnnouncement();
    final isPlayingThisAlert =
        audio.isCurrentlyPlaying(playable.id, AnnouncementType.general);
    final content = widget.alert.getContent(lang: _selectedLang);

    return AnimatedBuilder(
      animation: _glowAnim,
      builder: (context, child) {
        final glow = _glowAnim.value;
        final baseBorderColor =
            isPlayingThisAlert ? AppColors.playGreen : AppColors.divider;
        final baseBorderWidth = isPlayingThisAlert ? 2.0 : 1.0;
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: AppColors.darkSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: glow > 0.01
                  ? Color.lerp(baseBorderColor, AppColors.priorityHigh, glow)!
                  : baseBorderColor,
              width: glow > 0.01 ? 2.0 : baseBorderWidth,
            ),
            boxShadow: [
              if (glow > 0.01)
                BoxShadow(
                  color: AppColors.priorityHigh.withValues(alpha: glow * 0.55),
                  blurRadius: glow * 20,
                  spreadRadius: glow * 3,
                )
              else
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
            ],
          ),
          child: child,
        );
      },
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
              // Always show all supported languages; disable ones with no content.
              children: langDisplayNames.entries.map((entry) {
                final lang      = entry.key;
                final label     = entry.value;
                final isEnabled = widget.alert.availableLanguages.contains(lang);
                final isSelected = isEnabled && lang == _selectedLang;
                return Opacity(
                  opacity: isEnabled ? 1.0 : 0.35,
                  child: GestureDetector(
                    onTap: isEnabled ? () => setState(() => _selectedLang = lang) : null,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
                        label,
                        style: TextStyle(
                          color: isSelected ? Colors.white : AppColors.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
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
