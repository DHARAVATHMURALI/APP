import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/train_announcement.dart';
import '../providers/announcement_provider.dart';
import '../providers/audio_provider.dart';
import '../providers/notification_provider.dart';
import '../theme/app_theme.dart';
import '../utils/announcement_queue_details_parser.dart';
import 'priority_badge.dart';

class AnnouncementCard extends StatefulWidget {
  final TrainAnnouncementResponse train;

  /// Optional override for the PLAY button — used by FeedScreen to inject
  /// Bluetooth routing logic before the audio starts.
  /// Signature: (train, type, lang)
  final void Function(TrainAnnouncementResponse, AnnouncementType, String)?
      onPlayOverride;

  const AnnouncementCard({
    super.key,
    required this.train,
    this.onPlayOverride,
  });

  @override
  State<AnnouncementCard> createState() => _AnnouncementCardState();
}

class _AnnouncementCardState extends State<AnnouncementCard>
    with SingleTickerProviderStateMixin {
  late AnnouncementType _selectedType;
  late String _selectedLang;

  // Card is collapsed by default.
  bool _isExpanded = false;

  late AnimationController _glowController;
  late Animation<double> _glowAnim;

  NotificationProvider? _notifProvider;

  @override
  void initState() {
    super.initState();

    _selectedType = widget.train.defaultType;
    _selectedLang = _pickDefaultLang();

    _glowController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    // Fade in → hold → fade out
    _glowAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.0, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 20,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 1.0),
        weight: 40,
      ),
      TweenSequenceItem(
        tween:
            Tween(begin: 1.0, end: 0.0).chain(CurveTween(curve: Curves.easeIn)),
        weight: 40,
      ),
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
    final isHighlighted = _notifProvider?.highlightedId == widget.train.id &&
        _notifProvider?.highlightedType == 'announcement';

    if (isHighlighted && !_glowController.isAnimating) {
      _glowController.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(AnnouncementCard oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.train.id != widget.train.id) {
      _selectedType = widget.train.defaultType;
      _selectedLang = _pickDefaultLang();

      // Collapse when a different train is displayed.
      _isExpanded = false;
    }
  }

  @override
  void dispose() {
    _notifProvider?.removeListener(_onNotifChanged);
    _glowController.dispose();
    super.dispose();
  }

  String _pickDefaultLang() {
    final langs = widget.train.availableLanguages;

    if (langs.contains(defaultLang)) {
      return defaultLang;
    }

    return langs.isNotEmpty ? langs.first : defaultLang;
  }

  AnnouncementQueueDetails _getQueueDetails() {
    final texts = <String?>[];
    final arrivalTexts = <String?>[];
    final arrival = widget.train.arrival;
    if (arrival != null) {
      arrivalTexts.addAll(arrival.values.map((content) => content.textMsg));
    }

    for (final map in [
      widget.train.platformChange,
      widget.train.delay,
      widget.train.departure,
      widget.train.general,
      arrival,
    ]) {
      if (map != null) {
        texts.addAll(map.values.map((content) => content.textMsg));
      }
    }
    return AnnouncementQueueDetailsParser.parse(
      texts,
      arrivalTexts: arrivalTexts,
    );
  }

  void _toggleExpansion() {
    setState(() {
      _isExpanded = !_isExpanded;
    });
  }

  Widget _buildTrainName(AnnouncementQueueDetails queueDetails) {
    final route = TrainRouteDetails.parse(widget.train.trainName);
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              const Icon(
                Icons.location_on,
                color: AppColors.textSecondary,
                size: 16,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  route.from,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                ),
              ),
              if (route.to.isNotEmpty) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(
                    Icons.arrow_forward,
                    color: AppColors.railBlueLight,
                    size: 16,
                  ),
                ),
                Flexible(
                  child: Text(
                    route.to,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              if (queueDetails.platformNumber != null) ...[
                const SizedBox(width: 8),
                Text(
                  'P:${queueDetails.platformNumber}',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (queueDetails.arrivalTime != null) ...[
          const SizedBox(width: 8),
          const Icon(
            Icons.access_time,
            color: AppColors.textSecondary,
            size: 12,
          ),
          const SizedBox(width: 3),
          Text(
            queueDetails.arrivalTime!,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
          const SizedBox(width: 2.5),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final audio = context.watch<AudioProvider>();
    final queueDetails = _getQueueDetails();

    final isActive = audio.isCurrentTrain(widget.train.id);

    final isPlayingThisType =
        audio.isCurrentlyPlaying(widget.train.id, _selectedType);

    final borderColor = isActive
        ? AppColors.playGreen
        : widget.train.priority == AnnouncementPriority.high
            ? AppColors.priorityHigh
            : AppColors.divider;

    final borderWidth =
        (isActive || widget.train.priority == AnnouncementPriority.high)
            ? 2.0
            : 1.0;

    final selectedContent =
        widget.train.getContent(_selectedType, lang: _selectedLang);

    return AnimatedBuilder(
      animation: _glowAnim,
      builder: (context, child) {
        final glow = _glowAnim.value;

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: AppColors.darkSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: glow > 0.01
                  ? Color.lerp(
                      borderColor,
                      AppColors.railBlue,
                      glow,
                    )!
                  : borderColor,
              width: glow > 0.01 ? 2.0 : borderWidth,
            ),
            boxShadow: [
              if (glow > 0.01)
                BoxShadow(
                  color: AppColors.railBlue.withValues(alpha: glow * 0.5),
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
            // =========================================================
            // COLLAPSIBLE HEADER - TAP TO OPEN OR CLOSE
            // =========================================================
            InkWell(
              onTap: _toggleExpansion,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Station, priority, train number and date
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.railBlueDark,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            widget.train.stationCode,
                            style: const TextStyle(
                              color: AppColors.railBlueLight,
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        PriorityBadge(
                          priority: widget.train.priority,
                        ),
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.train,
                          color: AppColors.railBlueLight,
                          size: 18,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '${widget.train.trainNumber}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const Spacer(),
                        const SizedBox(width: 6),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.calendar_today,
                              color: AppColors.textSecondary,
                              size: 12,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              DateFormat('dd MMM')
                                  .format(widget.train.scheduleDate),
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),

                    const SizedBox(height: 6),

                    // Train name
                    _buildTrainName(queueDetails),
                  ],
                ),
              ),
            ),

            // =========================================================
            // EXPANDABLE CONTENT
            // =========================================================
            AnimatedSize(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOut,
              alignment: Alignment.topCenter,
              child: _isExpanded
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 12),

                        const Divider(
                          height: 1,
                          color: AppColors.divider,
                        ),

                        const SizedBox(height: 12),

                        // Announcement type selector
                        _TypeChips(
                          train: widget.train,
                          selectedType: _selectedType,
                          currentPlayingType:
                              isActive ? audio.currentType : null,
                          onSelected: (type) {
                            setState(() {
                              _selectedType = type;
                            });
                          },
                        ),

                        const SizedBox(height: 10),

                        // Language selector
                        _LangChips(
                          availableLanguages: widget.train.availableLanguages,
                          selectedLang: _selectedLang,
                          onSelected: (lang) {
                            setState(() {
                              _selectedLang = lang;
                            });
                          },
                        ),

                        const SizedBox(height: 12),

                        // Announcement message
                        if (selectedContent != null) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.darkBackground,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: AppColors.divider,
                              ),
                            ),
                            child: Text(
                              selectedContent.textMsg,
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 14,
                                height: 1.6,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],

                        // PLAY / REPEAT / DONE buttons
                        _ActionButtons(
                          train: widget.train,
                          selectedType: _selectedType,
                          selectedLang: _selectedLang,
                          isPlayingThisType: isPlayingThisType,
                          isActiveTrain: isActive,
                          onPlayOverride: widget.onPlayOverride,
                        ),
                      ],
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}

class _LangChips extends StatelessWidget {
  final List<String> availableLanguages;
  final String selectedLang;
  final ValueChanged<String> onSelected;

  const _LangChips({
    required this.availableLanguages,
    required this.selectedLang,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final available = availableLanguages.toSet();

    return Row(
      children: [
        const Icon(
          Icons.translate,
          color: AppColors.textSecondary,
          size: 16,
        ),
        const SizedBox(width: 6),
        ...langDisplayNames.entries.map((entry) {
          final lang = entry.key;
          final label = entry.value;

          final isEnabled = available.contains(lang);
          final isSelected = isEnabled && lang == selectedLang;

          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Opacity(
              opacity: isEnabled ? 1.0 : 0.35,
              child: GestureDetector(
                onTap: isEnabled ? () => onSelected(lang) : null,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.railBlue
                        : AppColors.darkBackground,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color:
                          isSelected ? AppColors.railBlue : AppColors.divider,
                      width: 1.5,
                    ),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      color:
                          isSelected ? Colors.white : AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}

// ================================================================
// ANNOUNCEMENT TYPE CHIP SELECTOR
// ================================================================

class _TypeChips extends StatelessWidget {
  final TrainAnnouncementResponse train;
  final AnnouncementType selectedType;
  final AnnouncementType? currentPlayingType;
  final ValueChanged<AnnouncementType> onSelected;

  const _TypeChips({
    required this.train,
    required this.selectedType,
    required this.currentPlayingType,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: train.availableTypes.map((type) {
        final isSelected = type == selectedType;
        final isPlaying = type == currentPlayingType;

        Color chipColor;
        Color textColor;

        if (isPlaying) {
          chipColor = AppColors.playGreen;
          textColor = Colors.white;
        } else if (isSelected) {
          chipColor = _typeColor(type);
          textColor = Colors.white;
        } else {
          chipColor = AppColors.darkBackground;
          textColor = AppColors.textSecondary;
        }

        return GestureDetector(
          onTap: () => onSelected(type),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: chipColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isSelected ? chipColor : AppColors.divider,
                width: 1.5,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isPlaying) ...[
                  const Icon(
                    Icons.graphic_eq,
                    color: Colors.white,
                    size: 14,
                  ),
                  const SizedBox(width: 4),
                ],
                Text(
                  type.displayName,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Color _typeColor(AnnouncementType type) {
    switch (type) {
      case AnnouncementType.delay:
        return AppColors.priorityHigh;

      case AnnouncementType.arrival:
        return AppColors.repeatBlue;

      case AnnouncementType.departure:
        return AppColors.priorityMedium;

      case AnnouncementType.general:
        return AppColors.doneGrey;

      case AnnouncementType.platformChange:
        return AppColors.platformChangeColor;
    }
  }
}

// ================================================================
// PLAY / REPEAT / DONE ACTION BUTTONS
// ================================================================

class _ActionButtons extends StatelessWidget {
  final TrainAnnouncementResponse train;
  final AnnouncementType selectedType;
  final String selectedLang;
  final bool isPlayingThisType;
  final bool isActiveTrain;

  final void Function(
    TrainAnnouncementResponse,
    AnnouncementType,
    String,
  )? onPlayOverride;

  const _ActionButtons({
    required this.train,
    required this.selectedType,
    required this.selectedLang,
    required this.isPlayingThisType,
    required this.isActiveTrain,
    this.onPlayOverride,
  });

  @override
  Widget build(BuildContext context) {
    final announcements = context.read<AnnouncementProvider>();
    final audio = context.read<AudioProvider>();

    return Row(
      children: [
        // PLAY BUTTON
        Expanded(
          flex: 5,
          child: SizedBox(
            height: 52,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: isPlayingThisType
                    ? AppColors.playGreen.withValues(alpha: 0.75)
                    : AppColors.playGreen,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: EdgeInsets.zero,
              ),
              icon: Icon(
                isPlayingThisType ? Icons.graphic_eq : Icons.play_arrow,
                size: 22,
              ),
              label: Text(
                isPlayingThisType ? 'PLAYING' : 'PLAY',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                ),
              ),
              onPressed: () {
                if (onPlayOverride != null) {
                  onPlayOverride!(
                    train,
                    selectedType,
                    selectedLang,
                  );
                } else {
                  audio.play(
                    train,
                    selectedType,
                    lang: selectedLang,
                  );
                }
              },
            ),
          ),
        ),

        const SizedBox(width: 8),

        // REPEAT BUTTON
        Expanded(
          flex: 4,
          child: SizedBox(
            height: 52,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.repeatBlue,
                side: const BorderSide(
                  color: AppColors.repeatBlue,
                  width: 1.5,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              icon: const Icon(
                Icons.replay,
                size: 18,
              ),
              label: const Text(
                'REPEAT',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              onPressed: () {
                if (audio.isCurrentTrain(train.id) &&
                    audio.currentType == selectedType) {
                  audio.replay();
                } else {
                  audio.play(
                    train,
                    selectedType,
                    lang: selectedLang,
                  );
                }
              },
            ),
          ),
        ),

        const SizedBox(width: 8),

        // DONE BUTTON
        Expanded(
          flex: 3,
          child: SizedBox(
            height: 52,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.doneGrey,
                side: const BorderSide(
                  color: AppColors.doneGrey,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              icon: const Icon(
                Icons.check,
                size: 18,
              ),
              label: const Text(
                'DONE',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              onPressed: () {
                if (audio.isCurrentTrain(train.id)) {
                  audio.stop();
                }

                announcements.markAsDone(train.id);
              },
            ),
          ),
        ),
      ],
    );
  }
}
