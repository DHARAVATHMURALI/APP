import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/train_announcement.dart';
import '../providers/announcement_provider.dart';
import '../providers/audio_provider.dart';
import '../providers/bluetooth_provider.dart';
import '../services/announcement_playback_service.dart';
import '../theme/app_theme.dart';
import '../widgets/announcement_card.dart';
import '../widgets/app_bottom_nav_bar.dart';
import '../widgets/audio_player_bar.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _play(
    TrainAnnouncementResponse train,
    AnnouncementType type,
    String language,
  ) {
    playAnnouncementWithBluetoothCheck(
      context: context,
      audio: context.read<AudioProvider>(),
      bluetooth: context.read<BluetoothProvider>(),
      train: train,
      type: type,
      language: language,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      appBar: AppBar(
        title: const Text('Search'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: TextField(
              controller: _searchController,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.search,
              onChanged: (value) => setState(() => _query = value.trim()),
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(
                hintText: 'Search here T-Number...',
                prefixIcon: const Icon(
                  Icons.search,
                  color: AppColors.textSecondary,
                ),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(
                          Icons.close,
                          color: AppColors.textSecondary,
                        ),
                        tooltip: 'Clear search',
                      ),
                filled: true,
                fillColor: AppColors.darkSurface,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.divider),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.divider),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.railBlue),
                ),
              ),
            ),
          ),
          Expanded(
            child: Consumer<AnnouncementProvider>(
              builder: (context, provider, _) {
                if (_query.isEmpty) {
                  return const Center(
                    child: Text(
                      'Search for a train number',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  );
                }

                final query = _query.toLowerCase();
                final matches = provider.announcements
                    .where((train) =>
                        train.trainNumber.toLowerCase().contains(query))
                    .toList();

                if (matches.isEmpty && provider.isLoading) {
                  return const Center(
                    child: CircularProgressIndicator(
                      color: AppColors.railBlue,
                    ),
                  );
                }

                if (matches.isEmpty) {
                  return Center(
                    child: Text(
                      'No trains found for "$_query"',
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  itemCount: matches.length,
                  itemBuilder: (context, index) {
                    final train = matches[index];
                    return AnnouncementCard(
                      key: ValueKey(train.id),
                      train: train,
                      onPlayOverride: _play,
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AudioPlayerBar(),
          AppBottomNavBar(
            selectedIndex: 0,
            onItemSelected: (index) {
              if (index == 1) {
                Navigator.pop(context);
              } else if (index == 2) {
                Navigator.pushNamed(context, '/my-space');
              }
            },
          ),
        ],
      ),
    );
  }
}
