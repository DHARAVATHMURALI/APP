import 'package:flutter/material.dart';

import '../models/train_announcement.dart';
import '../providers/audio_provider.dart';
import '../providers/bluetooth_provider.dart';
import '../theme/app_theme.dart';

void playAnnouncementWithBluetoothCheck({
  required BuildContext context,
  required AudioProvider audio,
  required BluetoothProvider bluetooth,
  required TrainAnnouncementResponse train,
  required AnnouncementType type,
  required String language,
}) {
  bluetooth.routeAudioToBoundSpeaker().then((_) {
    if (!context.mounted) return;
    if (bluetooth.hasBound && !bluetooth.isConnected) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(
                Icons.bluetooth_disabled,
                color: Colors.white,
                size: 16,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${bluetooth.binding!.deviceName} not connected. '
                  'Playing through default output.',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pushNamed(context, '/speaker-setup'),
                child: const Text(
                  'FIX',
                  style: TextStyle(color: AppColors.railBlueLight),
                ),
              ),
            ],
          ),
          backgroundColor: AppColors.priorityHighContainer,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  });

  audio.play(train, type, lang: language);
}
