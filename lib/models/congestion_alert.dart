import 'train_announcement.dart';

class CongestionAlert {
  final String id;
  final String alertId;
  final String stationId;
  final String zoneId;
  final DateTime updatedAt;
  final LangContentMap i18n;

  const CongestionAlert({
    required this.id,
    required this.alertId,
    required this.stationId,
    required this.zoneId,
    required this.updatedAt,
    required this.i18n,
  });

  factory CongestionAlert.fromJson(Map<String, dynamic> json) {
    String parseId(dynamic raw) {
      if (raw is Map<String, dynamic>) {
        return raw[r'$oid'] as String? ?? '';
      }
      return raw?.toString() ?? '';
    }

    DateTime parseDate(dynamic raw) {
      if (raw is Map<String, dynamic>) {
        final value = raw[r'$date'] as String?;
        if (value != null) return DateTime.tryParse(value) ?? DateTime.now();
      }
      if (raw is String) return DateTime.tryParse(raw) ?? DateTime.now();
      return DateTime.now();
    }

    final i18nRaw = (json['i18n'] as Map<String, dynamic>?) ?? {};
    final langMap = <String, AnnouncementContent>{};
    for (final entry in i18nRaw.entries) {
      final contentRaw = entry.value;
      if (contentRaw is Map<String, dynamic>) {
        final content = AnnouncementContent.fromJson(contentRaw);
        if (content.audioUrl.isNotEmpty) {
          langMap[entry.key] = content;
        }
      }
    }

    return CongestionAlert(
      id: parseId(json['_id']).isNotEmpty ? parseId(json['_id']) : (json['alert_id'] as String? ?? ''),
      alertId: json['alert_id'] as String? ?? '',
      stationId: json['station_id'] as String? ?? '',
      zoneId: json['zone_id'] as String? ?? '',
      updatedAt: parseDate(json['updated_at'] ?? json['timestamp']),
      i18n: langMap,
    );
  }

  List<String> get availableLanguages {
    final langs = i18n.keys.toList()
      ..sort((a, b) {
        if (a == defaultLang) return -1;
        if (b == defaultLang) return 1;
        return a.compareTo(b);
      });
    return langs;
  }

  AnnouncementContent? getContent({String lang = defaultLang}) {
    return i18n[lang] ?? i18n[defaultLang] ?? (i18n.isNotEmpty ? i18n.values.first : null);
  }

  TrainAnnouncementResponse toPlayableAnnouncement() {
    return TrainAnnouncementResponse(
      id: 'alert_$id',
      scheduleDate: updatedAt,
      stationCode: stationId,
      trainNumber: 'ALERT',
      trainName: alertId,
      general: i18n,
      createdAt: updatedAt,
      updatedAt: updatedAt,
    );
  }
}
