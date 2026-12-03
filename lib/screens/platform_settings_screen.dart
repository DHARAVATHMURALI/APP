import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/announcement_provider.dart';
import '../providers/settings_provider.dart';
import '../theme/app_theme.dart';

class PlatformSettingsScreen extends StatelessWidget {
  const PlatformSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final announcements = context.watch<AnnouncementProvider>();
    final platforms = announcements.availablePlatformNumbers;
    final selectedPlatforms = settings.selectedPlatforms;
    final platformTrainCounts = <int, int>{};
    for (final train in announcements.announcements) {
      final platform = announcements.platformNumberFor(train);
      if (platform != null) {
        platformTrainCounts.update(
          platform,
          (count) => count + 1,
          ifAbsent: () => 1,
        );
      }
    }
    final allSelected =
        platforms.isNotEmpty && platforms.every(selectedPlatforms.contains);

    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      appBar: AppBar(
        title: const Text('Settings'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
          tooltip: 'Back',
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 30, 20, 20),
              children: [
                const Text(
                  'Platform Selection',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Select the platforms for which you want to view train announcements.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 16,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 30),
                _PlatformOption(
                  title: 'Select All',
                  icon: Icons.select_all,
                  selected: allSelected,
                  onTap: platforms.isEmpty
                      ? null
                      : () => settings.setSelectedPlatforms(
                            allSelected ? <int>{} : platforms.toSet(),
                          ),
                ),
                if (platforms.isEmpty) ...[
                  const SizedBox(height: 20),
                  const Text(
                    'No current trains have a platform number yet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ] else ...[
                  for (final platform in platforms) ...[
                    const SizedBox(height: 12),
                    _PlatformOption(
                      title: 'Platform $platform',
                      subtitle:
                          '${platformTrainCounts[platform] ?? 0} current train(s)',
                      icon: Icons.train,
                      selected: selectedPlatforms.contains(platform),
                      onTap: () {
                        final updated = Set<int>.from(selectedPlatforms);
                        if (!updated.add(platform)) {
                          updated.remove(platform);
                        }
                        settings.setSelectedPlatforms(updated);
                      },
                    ),
                  ],
                ],
              ],
            ),
          ),
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: SizedBox(
              width: double.infinity,
              height: 64,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.railBlue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  'Optimize',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlatformOption extends StatelessWidget {
  const _PlatformOption({
    required this.title,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.darkBackground,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          constraints: const BoxConstraints(minHeight: 76),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFF555555), width: 1.5),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              Icon(icon, color: const Color(0xFFD8D0DD), size: 28),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 18,
                        fontWeight:
                            title == 'Select All' ? FontWeight.w700 : null,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Checkbox(
                value: selected,
                onChanged: onTap == null ? null : (_) => onTap!(),
                activeColor: AppColors.railBlue,
                side: const BorderSide(color: Color(0xFFD8D0DD), width: 2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
