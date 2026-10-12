// lib/services/update_service.dart
//
// Checks whether a newer app version is available by reading small config
// values from Firebase RTDB, and opens the Play Store listing on demand.
//
// RTDB layout expected at `app_config`:
//   {
//     "latest_version_code": 5,   // int — bump this whenever a new build is published
//     "min_version_code": 4,      // int — builds below this are force-updated
//     "update_message": "..."     // optional string shown in the dialog
//   }
//
// Fails open: any error (missing config, permission-denied, offline) is
// treated as "no update available" so the splash screen never gets stuck.

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

enum UpdateUrgency { none, soft, force }

class UpdateCheckResult {
  final UpdateUrgency urgency;
  final String? message;
  const UpdateCheckResult(this.urgency, this.message);
}

class UpdateService {
  static final UpdateService instance = UpdateService._();
  factory UpdateService() => instance;
  UpdateService._();

  static const _dbUrl =
      'https://tridemobility-default-rtdb.asia-southeast1.firebasedatabase.app';
  static const _playStoreId = 'com.tridemobility.suraksha';

  FirebaseDatabase get _db => FirebaseDatabase.instanceFor(
        app: Firebase.app(),
        databaseURL: _dbUrl,
      );

  Future<UpdateCheckResult> checkForUpdate() async {
    try {
      final info = await PackageInfo.fromPlatform();
      final currentCode = int.tryParse(info.buildNumber) ?? 0;

      final snapshot = await _db.ref('app_config').get();
      if (!snapshot.exists) {
        debugPrint('[ FB - UPDATE] No app_config in RTDB — skipping update check');
        return const UpdateCheckResult(UpdateUrgency.none, null);
      }

      final data = Map<String, dynamic>.from(snapshot.value as Map);
      final latest = data['latest_version_code'] as int?;
      final minSupported = data['min_version_code'] as int?;
      final message = data['update_message'] as String?;

      debugPrint('[ FB - UPDATE] current=$currentCode latest=$latest min=$minSupported');

      if (minSupported != null && currentCode < minSupported) {
        return UpdateCheckResult(UpdateUrgency.force, message);
      }
      if (latest != null && currentCode < latest) {
        return UpdateCheckResult(UpdateUrgency.soft, message);
      }
      return const UpdateCheckResult(UpdateUrgency.none, null);
    } catch (e) {
      debugPrint('[ FB - UPDATE] Check failed (treated as no-update): $e');
      return const UpdateCheckResult(UpdateUrgency.none, null);
    }
  }

  Future<void> openPlayStore() async {
    final marketUri = Uri.parse('market://details?id=$_playStoreId');
    final webUri = Uri.parse(
        'https://play.google.com/store/apps/details?id=$_playStoreId');
    try {
      if (await canLaunchUrl(marketUri)) {
        await launchUrl(marketUri);
        return;
      }
    } catch (_) {
      // fall through to web URL
    }
    await launchUrl(webUri, mode: LaunchMode.externalApplication);
  }
}
