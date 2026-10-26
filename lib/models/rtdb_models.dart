// lib/models/rtdb_models.dart
//
// Data models for Firebase Realtime Database paths:
//   announcements/recent    → List<RtdbAnnouncement>
//   announcements/congestion → RtdbCongestion

class RtdbI18nContent {
  final String text;
  final String audioUrl;
  final String audioStatus;
  final String audioError;

  const RtdbI18nContent({
    required this.text,
    required this.audioUrl,
    this.audioStatus = '',
    this.audioError = '',
  });

  factory RtdbI18nContent.fromJson(Map<String, dynamic> json) {
    return RtdbI18nContent(
      text: json['text'] as String? ?? '',
      audioUrl: json['audio_url'] as String? ?? json['audiourl'] as String? ?? '',
      audioStatus: json['audio_status'] as String? ?? '',
      audioError: json['audio_error'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'text': text,
        'audio_url': audioUrl,
        'audio_status': audioStatus,
        'audio_error': audioError,
      };
}

class RtdbTypeContent {
  final String textMsg;
  final String audioUrl;

  const RtdbTypeContent({required this.textMsg, required this.audioUrl});

  factory RtdbTypeContent.fromJson(Map<String, dynamic> json) {
    return RtdbTypeContent(
      textMsg: json['textmsg'] as String? ?? json['text'] as String? ?? '',
      audioUrl: json['audiourl'] as String? ?? json['audio_url'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'textmsg': textMsg,
        'audiourl': audioUrl,
      };
}

/// Corresponds to a single item in announcements/recent list.
class RtdbAnnouncement {
  final String id;
  final String trainNumber;
  final String trainName;
  final String stationCode;
  final DateTime scheduleDate;
  final DateTime arrivalTime;
  final DateTime updatedAt;

  // Flat announcement type fields (legacy format)
  final RtdbTypeContent? arrival;
  final RtdbTypeContent? departure;
  final RtdbTypeContent? delay;
  final RtdbTypeContent? general;
  final RtdbTypeContent? platformChange;

  // i18n nested: announcementType → languageCode → content
  final Map<String, Map<String, RtdbI18nContent>> i18n;

  const RtdbAnnouncement({
    required this.id,
    required this.trainNumber,
    required this.trainName,
    required this.stationCode,
    required this.scheduleDate,
    required this.arrivalTime,
    required this.updatedAt,
    this.arrival,
    this.departure,
    this.delay,
    this.general,
    this.platformChange,
    this.i18n = const {},
  });

  factory RtdbAnnouncement.fromJson(Map<String, dynamic> json) {
    DateTime parseDate(dynamic raw) {
      if (raw is String && raw.isNotEmpty) {
        return DateTime.tryParse(raw) ?? DateTime.now();
      }
      return DateTime.now();
    }

    RtdbTypeContent? parseType(dynamic raw) {
      if (raw == null) return null;
      if (raw is Map) {
        return RtdbTypeContent.fromJson(Map<String, dynamic>.from(raw));
      }
      return null;
    }

    RtdbTypeContent? parsePlatformChange(dynamic raw) {
      final flat = parseType(raw);
      if (flat != null && flat.textMsg.isNotEmpty) return flat;
      if (raw is! Map) return flat;
      final eng = raw['eng'];
      if (eng is Map) {
        final content = RtdbTypeContent.fromJson(Map<String, dynamic>.from(eng));
        if (content.textMsg.isNotEmpty) return content;
      }
      for (final value in raw.values) {
        if (value is Map) {
          final content = RtdbTypeContent.fromJson(Map<String, dynamic>.from(value));
          if (content.textMsg.isNotEmpty) return content;
        }
      }
      return flat;
    }

    // Parse i18n: { "arrival": { "eng": {...}, "hin": {...} }, ... }
    final i18nRaw = json['i18n'];
    final i18nMap = <String, Map<String, RtdbI18nContent>>{};
    if (i18nRaw is Map) {
      for (final typeEntry in i18nRaw.entries) {
        final typeKey = typeEntry.key as String;
        final langMap = <String, RtdbI18nContent>{};
        if (typeEntry.value is Map) {
          for (final langEntry in (typeEntry.value as Map).entries) {
            if (langEntry.value is Map) {
              langMap[langEntry.key as String] = RtdbI18nContent.fromJson(
                Map<String, dynamic>.from(langEntry.value as Map),
              );
            }
          }
        }
        if (langMap.isNotEmpty) i18nMap[typeKey] = langMap;
      }
    }

    final id = json['_id'] as String? ?? json['id'] as String? ?? '';
    final trainNumber = json['train_number'] as String? ?? '';
    final stationCode = json['station_code'] as String? ?? '';

    return RtdbAnnouncement(
      id: id.isNotEmpty
          ? id
          : '${trainNumber}_${stationCode}_${json['schedule_date']}',
      trainNumber: trainNumber,
      trainName: json['train_name'] as String? ?? '',
      stationCode: stationCode,
      scheduleDate: parseDate(json['schedule_date']),
      arrivalTime: parseDate(json['arrival_time']),
      updatedAt: parseDate(json['updated_at']),
      arrival: parseType(json['arrival']),
      departure: parseType(json['departure']),
      delay: parseType(json['delay']),
      general: parseType(json['general']),
      platformChange: parsePlatformChange(json['platform_change']),
      i18n: i18nMap,
    );
  }

  Map<String, dynamic> toJson() => {
        '_id': id,
        'train_number': trainNumber,
        'train_name': trainName,
        'station_code': stationCode,
        'schedule_date': scheduleDate.toIso8601String(),
        'arrival_time': arrivalTime.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
        if (arrival != null) 'arrival': arrival!.toJson(),
        if (departure != null) 'departure': departure!.toJson(),
        if (delay != null) 'delay': delay!.toJson(),
        if (general != null) 'general': general!.toJson(),
        if (platformChange != null) 'platform_change': platformChange!.toJson(),
        'i18n': i18n.map(
          (type, langs) => MapEntry(
            type,
            langs.map((lang, content) => MapEntry(lang, content.toJson())),
          ),
        ),
      };

  /// Short message for notification panel.
  /// Platform change is shown first when present, then the existing
  /// delay → arrival → departure → general message.
  String get summaryMessage {
    final platformText = _platformChangeText();
    final existingText = _existingOrderText();
    if (platformText != null && existingText != null) {
      return '$platformText\n\n$existingText';
    }
    return existingText ?? platformText ?? 'Announcement for $trainNumber $trainName';
  }

  /// Unchanged priority: delay, then arrival, then departure, then general.
  String? _existingOrderText() {
    for (final type in [delay, arrival, departure, general]) {
      if (type != null && type.textMsg.isNotEmpty) return type.textMsg;
    }
    for (final typeKey in ['delay', 'arrival', 'departure', 'general']) {
      final langs = i18n[typeKey];
      if (langs != null) {
        final content = langs['eng'] ?? langs.values.firstOrNull;
        if (content != null && content.text.isNotEmpty) return content.text;
      }
    }
    return null;
  }

  String? _platformChangeText() {
    if (platformChange != null && platformChange!.textMsg.isNotEmpty) {
      return platformChange!.textMsg;
    }
    final platformLangs = i18n['platform_change'];
    if (platformLangs != null) {
      final content = platformLangs['eng'] ?? platformLangs.values.firstOrNull;
      if (content != null && content.text.isNotEmpty) return content.text;
    }
    return null;
  }

  /// Highest-priority type label for the notification.
  String get primaryTypeLabel {
    if (delay != null || i18n.containsKey('delay')) return 'DELAY';
    if (arrival != null || i18n.containsKey('arrival')) return 'ARRIVAL';
    if (departure != null || i18n.containsKey('departure')) return 'DEPARTURE';
    return 'GENERAL';
  }

  /// All announcement types that have content.
  List<String> get availableTypes {
    final types = <String>[];
    if (delay != null || i18n.containsKey('delay')) types.add('delay');
    if (arrival != null || i18n.containsKey('arrival')) types.add('arrival');
    if (departure != null || i18n.containsKey('departure')) types.add('departure');
    if (general != null || i18n.containsKey('general')) types.add('general');
    return types;
  }

  /// All language codes present across all types.
  List<String> get availableLanguages {
    final langs = <String>{};
    for (final langMap in i18n.values) {
      langs.addAll(langMap.keys);
    }
    final sorted = langs.toList()
      ..sort((a, b) {
        if (a == 'eng') return -1;
        if (b == 'eng') return 1;
        return a.compareTo(b);
      });
    return sorted;
  }

  /// Get i18n content for a specific type and language, with English fallback.
  RtdbI18nContent? getI18nContent(String type, String lang) {
    final langs = i18n[type];
    if (langs == null) return null;
    return langs[lang] ?? langs['eng'] ?? langs.values.firstOrNull;
  }
}

/// Corresponds to announcements/congestion (single object).
class RtdbCongestion {
  final String alertId;
  final String stationId;
  final String zoneId;
  final int peopleCount;
  final DateTime timestamp;
  final DateTime updatedAt;
  final Map<String, RtdbI18nContent> i18n;

  const RtdbCongestion({
    required this.alertId,
    required this.stationId,
    required this.zoneId,
    required this.peopleCount,
    required this.timestamp,
    required this.updatedAt,
    this.i18n = const {},
  });

  factory RtdbCongestion.fromJson(Map<String, dynamic> json) {
    DateTime parseDate(dynamic raw) {
      if (raw is String && raw.isNotEmpty) {
        return DateTime.tryParse(raw) ?? DateTime.now();
      }
      return DateTime.now();
    }

    final i18nRaw = json['i18n'];
    final i18nMap = <String, RtdbI18nContent>{};
    if (i18nRaw is Map) {
      for (final entry in i18nRaw.entries) {
        if (entry.value is Map) {
          i18nMap[entry.key as String] = RtdbI18nContent.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
        }
      }
    }

    return RtdbCongestion(
      alertId: json['alert_id'] as String? ?? '',
      stationId: json['station_id'] as String? ?? '',
      zoneId: json['zone_id'] as String? ?? '',
      peopleCount: (json['people_count'] as num?)?.toInt() ?? 0,
      timestamp: parseDate(json['timestamp']),
      updatedAt: parseDate(json['updated_at']),
      i18n: i18nMap,
    );
  }

  Map<String, dynamic> toJson() => {
        'alert_id': alertId,
        'station_id': stationId,
        'zone_id': zoneId,
        'people_count': peopleCount,
        'timestamp': timestamp.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
        'i18n': i18n.map((lang, content) => MapEntry(lang, content.toJson())),
      };

  String get summaryMessage {
    final eng = i18n['eng'];
    if (eng != null && eng.text.isNotEmpty) return eng.text;
    return '$zoneId is congested with $peopleCount people';
  }

  List<String> get availableLanguages {
    final langs = i18n.keys.toList()
      ..sort((a, b) {
        if (a == 'eng') return -1;
        if (b == 'eng') return 1;
        return a.compareTo(b);
      });
    return langs;
  }

  RtdbI18nContent? getContent(String lang) {
    return i18n[lang] ?? i18n['eng'] ?? (i18n.isNotEmpty ? i18n.values.first : null);
  }
}
