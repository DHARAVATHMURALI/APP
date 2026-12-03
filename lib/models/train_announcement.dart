// lib/models/train_announcement.dart
//
// Supports both legacy flat format and new i18n multi-language format.
//
// Legacy:  { "arrival": { "textmsg": "...", "audiourl": "..." }, ... }
// New:     { "i18n": { "arrival": { "eng": { "text": "...", "audiourl": "..." }, ... }, ... } }

import 'package:flutter/foundation.dart';

enum AnnouncementType {
  delay,
  arrival,
  departure,
  general,
  platformChange;

  String get displayName {
    switch (this) {
      case AnnouncementType.delay:
        return 'DELAY';
      case AnnouncementType.arrival:
        return 'ARRIVAL';
      case AnnouncementType.departure:
        return 'DEPARTURE';
      case AnnouncementType.general:
        return 'GENERAL';
      case AnnouncementType.platformChange:
        return 'PF CHANGE';
    }
  }

  String get jsonKey {
    switch (this) {
      case AnnouncementType.delay:
        return 'delay';
      case AnnouncementType.arrival:
        return 'arrival';
      case AnnouncementType.departure:
        return 'departure';
      case AnnouncementType.general:
        return 'general';
      case AnnouncementType.platformChange:
        return 'platform_change';
    }
  }
}

/// A single announcement's text and audio URL for one language.
class AnnouncementContent {
  final String textMsg;
  final String audioUrl;

  const AnnouncementContent({
    required this.textMsg,
    required this.audioUrl,
  });

  factory AnnouncementContent.fromJson(Map<String, dynamic> json) {
    String rawUrl =
        json['audiourl'] as String? ?? json['audio_url'] as String? ?? '';
    // Strip trailing %22 (URL-encoded double-quote) that the API appends
    if (rawUrl.endsWith('%22')) {
      rawUrl = rawUrl.substring(0, rawUrl.length - 3);
    }
    return AnnouncementContent(
      textMsg: json['textmsg'] as String? ?? json['text'] as String? ?? '',
      audioUrl: rawUrl,
    );
  }

  Map<String, dynamic> toJson() => {
        'textmsg': textMsg,
        'audiourl': audioUrl,
      };
}

/// Language-keyed content for one announcement type (e.g. arrival).
/// Keys are language codes: "eng", "hin", "tel", etc.
typedef LangContentMap = Map<String, AnnouncementContent>;

/// Supported display labels for language chips.
const Map<String, String> langDisplayNames = {
  'eng': 'ENG',
  'hin': 'HIN',
  'tel': 'TEL',
};

const String defaultLang = 'eng';

/// One document per train from the backend.
class TrainAnnouncementResponse {
  final String id;
  final DateTime scheduleDate;
  final String stationCode;
  final String trainNumber;
  final String trainName;

  /// Each type maps language code → content. Null if type not present.
  final LangContentMap? arrival;
  final LangContentMap? delay;
  final LangContentMap? departure;
  final LangContentMap? general;
  final LangContentMap? platformChange;

  final DateTime createdAt;
  final DateTime updatedAt;

  final bool isDone;

  const TrainAnnouncementResponse({
    required this.id,
    required this.scheduleDate,
    required this.stationCode,
    required this.trainNumber,
    required this.trainName,
    this.arrival,
    this.delay,
    this.departure,
    this.general,
    this.platformChange,
    required this.createdAt,
    required this.updatedAt,
    this.isDone = false,
  });

  // ── JSON parsing ──────────────────────────────────────────────────────────

  factory TrainAnnouncementResponse.fromJson(Map<String, dynamic> json) {
    String parseId(dynamic raw) {
      if (raw is Map) return raw['\$oid'] as String? ?? '';
      if (raw is String && raw.isNotEmpty) return raw;
      return raw?.toString() ?? '';
    }

    DateTime parseDate(dynamic raw) {
      if (raw is Map) {
        final dateStr = raw['\$date'] as String?;
        if (dateStr != null) return DateTime.parse(dateStr);
      }
      if (raw is String && raw.isNotEmpty) {
        return DateTime.tryParse(raw) ?? DateTime.now();
      }
      return DateTime.now();
    }

    /// Parse a single language object → AnnouncementContent
    AnnouncementContent? parseSingle(dynamic raw) {
      if (raw == null) return null;
      if (raw is Map<String, dynamic>) {
        return AnnouncementContent.fromJson(raw);
      }
      return null;
    }

    /// Parse i18n block: { "eng": {...}, "hin": {...}, "tel": {...} }
    LangContentMap? parseLangMap(dynamic raw) {
      if (raw == null) return null;
      if (raw is! Map<String, dynamic>) return null;

      final map = <String, AnnouncementContent>{};
      for (final entry in raw.entries) {
        final content = parseSingle(entry.value);
        if (content != null &&
            (content.audioUrl.isNotEmpty || content.textMsg.isNotEmpty)) {
          map[entry.key] = content;
        }
      }
      return map.isEmpty ? null : map;
    }

    /// Parse a type field: handles both legacy flat and i18n nested format.
    /// Legacy: { "textmsg": "...", "audiourl": "..." }
    /// i18n:   { "eng": { "text": "...", "audiourl": "..." }, ... }
    LangContentMap? parseTypeField(dynamic raw) {
      if (raw == null) return null;
      if (raw is! Map<String, dynamic>) return null;

      // Legacy format has "textmsg" or "audiourl" at the top level
      if (raw.containsKey('textmsg') ||
          raw.containsKey('audiourl') ||
          raw.containsKey('text')) {
        final content = parseSingle(raw);
        if (content != null &&
            (content.audioUrl.isNotEmpty || content.textMsg.isNotEmpty)) {
          return {defaultLang: content};
        }
        return null;
      }

      // i18n format: keys are language codes
      return parseLangMap(raw);
    }

    // ── ID resolution ─────────────────────────────────────────────────────
    String id = parseId(json['_id']);
    if (id.isEmpty) id = parseId(json['id']);
    final trainNumber = json['train_number'] as String? ?? '';
    final stationCode = json['station_code'] as String? ?? '';
    final rawScheduleDate = json['schedule_date']?.toString() ?? '';
    final scheduleDate = parseDate(json['schedule_date']);
    if (id.isEmpty) {
      id = '${trainNumber}_${stationCode}_$rawScheduleDate';
    }

    // ── Parse announcement content ────────────────────────────────────────
    final i18n = json['i18n'] as Map<String, dynamic>?;

    LangContentMap? arrivalMap;
    LangContentMap? delayMap;
    LangContentMap? departureMap;
    LangContentMap? generalMap;
    LangContentMap? platformChangeMap;

    if (i18n != null) {
      debugPrint(
          '── i18n FOUND for train $trainNumber ── keys: ${i18n.keys.toList()}');
      arrivalMap = parseLangMap(i18n['arrival']);
      delayMap = parseLangMap(i18n['delay']);
      departureMap =
          parseLangMap(i18n['dep']) ?? parseLangMap(i18n['departure']);
      generalMap = parseLangMap(i18n['general']);
      platformChangeMap = parseLangMap(i18n['platform_change']) ??
          parseTypeField(json['platform_change']);
      debugPrint('   arrival langs: ${arrivalMap?.keys.toList()}');
      debugPrint('   delay langs:   ${delayMap?.keys.toList()}');
      debugPrint('   dep langs:     ${departureMap?.keys.toList()}');
      debugPrint('   general langs: ${generalMap?.keys.toList()}');
      debugPrint(
          '   platform_change langs: ${platformChangeMap?.keys.toList()}');
    } else {
      debugPrint(
          '── NO i18n for train $trainNumber ── top-level keys: ${json.keys.toList()}');
      arrivalMap = parseTypeField(json['arrival']);
      delayMap = parseTypeField(json['delay']);
      departureMap =
          parseTypeField(json['departure']) ?? parseTypeField(json['dep']);
      generalMap = parseTypeField(json['general']);
      platformChangeMap = parseTypeField(json['platform_change']);
    }

    return TrainAnnouncementResponse(
      id: id,
      scheduleDate: scheduleDate,
      stationCode: stationCode,
      trainNumber: trainNumber,
      trainName: json['train_name'] as String? ?? '',
      arrival: arrivalMap,
      delay: delayMap,
      departure: departureMap,
      general: generalMap,
      platformChange: platformChangeMap,
      createdAt: parseDate(json['created_at']),
      updatedAt: parseDate(json['updated_at']),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  /// Get the LangContentMap for a type.
  LangContentMap? _mapFor(AnnouncementType type) {
    switch (type) {
      case AnnouncementType.arrival:
        return arrival;
      case AnnouncementType.delay:
        return delay;
      case AnnouncementType.departure:
        return departure;
      case AnnouncementType.general:
        return general;
      case AnnouncementType.platformChange:
        return platformChange;
    }
  }

  /// Get content for a specific type + language. Falls back to English.
  AnnouncementContent? getContent(AnnouncementType type,
      {String lang = defaultLang}) {
    final map = _mapFor(type);
    if (map == null) return null;
    return map[lang] ?? map[defaultLang] ?? map.values.firstOrNull;
  }

  /// Returns the types that have at least one language with audio.
  List<AnnouncementType> get availableTypes {
    final types = <AnnouncementType>[];
    if (_hasContent(delay)) types.add(AnnouncementType.delay);
    if (_hasContent(arrival)) types.add(AnnouncementType.arrival);
    if (_hasContent(departure)) types.add(AnnouncementType.departure);
    if (_hasContent(general)) types.add(AnnouncementType.general);
    if (_hasContent(platformChange)) types.add(AnnouncementType.platformChange);
    return types;
  }

  bool _hasContent(LangContentMap? map) =>
      map != null && map.values.any((c) => c.audioUrl.isNotEmpty);

  /// Priority type: delay > arrival > departure > general
  AnnouncementType get defaultType {
    if (_hasContent(delay)) return AnnouncementType.delay;
    if (_hasContent(arrival)) return AnnouncementType.arrival;
    if (_hasContent(departure)) return AnnouncementType.departure;
    if (_hasContent(general)) return AnnouncementType.general;
    if (_hasContent(platformChange)) return AnnouncementType.platformChange;
    return AnnouncementType.general;
  }

  /// All language codes available across all types.
  List<String> get availableLanguages {
    final langs = <String>{};
    for (final map in [arrival, delay, departure, general, platformChange]) {
      if (map != null) langs.addAll(map.keys);
    }
    // Sort: eng first, then alphabetical
    final sorted = langs.toList()
      ..sort((a, b) {
        if (a == defaultLang) return -1;
        if (b == defaultLang) return 1;
        return a.compareTo(b);
      });
    return sorted;
  }

  AnnouncementPriority get priority {
    if (availableTypes.contains(AnnouncementType.delay)) {
      return AnnouncementPriority.high;
    }
    if (availableTypes.contains(AnnouncementType.arrival) ||
        availableTypes.contains(AnnouncementType.departure)) {
      return AnnouncementPriority.medium;
    }
    return AnnouncementPriority.low;
  }

  TrainAnnouncementResponse copyWith({bool? isDone}) {
    return TrainAnnouncementResponse(
      id: id,
      scheduleDate: scheduleDate,
      stationCode: stationCode,
      trainNumber: trainNumber,
      trainName: trainName,
      arrival: arrival,
      delay: delay,
      departure: departure,
      general: general,
      platformChange: platformChange,
      createdAt: createdAt,
      updatedAt: updatedAt,
      isDone: isDone ?? this.isDone,
    );
  }
}

enum AnnouncementPriority {
  high,
  medium,
  low;

  String get displayName {
    switch (this) {
      case AnnouncementPriority.high:
        return 'HIGH';
      case AnnouncementPriority.medium:
        return 'MED';
      case AnnouncementPriority.low:
        return 'LOW';
    }
  }
}
