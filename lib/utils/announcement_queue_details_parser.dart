class AnnouncementQueueDetails {
  final int? platformNumber;
  final String? arrivalTime;

  const AnnouncementQueueDetails({
    this.platformNumber,
    this.arrivalTime,
  });
}

class TrainRouteDetails {
  final String from;
  final String to;

  const TrainRouteDetails({
    required this.from,
    required this.to,
  });

  static TrainRouteDetails parse(String trainName) {
    final separatorIndex = trainName.indexOf('-');
    if (separatorIndex < 0) {
      final cleaned = _cleanLocation(trainName);
      return TrainRouteDetails(from: cleaned, to: '');
    }

    final from = _cleanLocation(
      trainName.substring(0, separatorIndex).trim(),
    );
    final to = _cleanLocation(
      trainName.substring(separatorIndex + 1).trim(),
    );
    return TrainRouteDetails(from: from, to: to);
  }

  static String _cleanLocation(String location) {
    final cleaned = location.replaceAll(RegExp(r'[()[\],]'), ' ').trim();
    if (cleaned.isEmpty) return '';

    final words = cleaned.split(RegExp(r'\s+'));
    if (words.isEmpty) return '';

    return words.first.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').trim();
  }
}

class AnnouncementQueueDetailsParser {
  static AnnouncementQueueDetails parse(
    Iterable<String?> texts, {
    Iterable<String?>? arrivalTexts,
  }) {
    final cleaned = <String>[];
    for (final text in texts) {
      if (text != null && text.trim().isNotEmpty) {
        cleaned.add(text.trim());
      }
    }
    final combined = cleaned.join('\n');
    final arrivalText = arrivalTexts == null
        ? combined
        : arrivalTexts
            .where((text) => text != null && text.trim().isNotEmpty)
            .map((text) => text!.trim())
            .join('\n');

    if (combined.isEmpty) {
      return const AnnouncementQueueDetails();
    }

    return AnnouncementQueueDetails(
      platformNumber: _parsePlatform(combined),
      arrivalTime: _parseArrivalTime(arrivalText),
    );
  }

  static int? _parsePlatform(String text) {
    final normalized = text.toLowerCase();
    final pattern = RegExp(
      r'\b(?:platform|pf)\.?\s*(?:no\.?|number)?\s*(?:is\s*)?'
      r'(?:[-:]\s*)?(?:\bto\s*)?(one|two|three|four|five|six|seven|eight|nine|ten|'
      r'\d{1,2})\b',
      caseSensitive: false,
    );
    final match = pattern.firstMatch(normalized);
    if (match == null) return null;

    final value = match.group(1)?.trim();
    if (value == null) return null;
    final number = int.tryParse(value);
    if (number != null) return number;

    const words = <String, int>{
      'one': 1,
      'two': 2,
      'three': 3,
      'four': 4,
      'five': 5,
      'six': 6,
      'seven': 7,
      'eight': 8,
      'nine': 9,
      'ten': 10,
    };
    return words[value];
  }

  static String? _parseArrivalTime(String text) {
    final normalized = text.toLowerCase();

    final spokenMatch = RegExp(
      r'\b(?<hour>twelve|eleven|ten|nine|eight|seven|six|five|four|three|two|one)'
      r'\s+(?<minute>zero|oh|fifty(?:[\s-]+(?:one|two|three|four|five|six|seven|eight|nine))?|'
      r'forty(?:[\s-]+(?:one|two|three|four|five|six|seven|eight|nine))?|'
      r'thirty(?:[\s-]+(?:one|two|three|four|five|six|seven|eight|nine))?|'
      r'twenty(?:[\s-]+(?:one|two|three|four|five|six|seven|eight|nine))?|'
      r'nineteen|eighteen|seventeen|'
      r'sixteen|fifteen|fourteen|thirteen|twelve|eleven|ten|nine|'
      r'eight|seven|six|five|four|three|two|one)'
      r'(?:\s+(?:in\s+the\s+)?(?<period>morning|afternoon|evening|night|a\.?m\.?|p\.?m\.?))\b',
      caseSensitive: false,
    ).firstMatch(normalized);
    if (spokenMatch != null) {
      final hour = _parseSpokenNumber(spokenMatch.namedGroup('hour')!);
      final minute = _parseSpokenNumber(spokenMatch.namedGroup('minute')!);
      final period = spokenMatch.namedGroup('period')!.replaceAll('.', '');
      if (hour == null || minute == null || hour > 12 || minute > 59) {
        return null;
      }

      return _formatSpokenTime(hour, minute, period);
    }

    final spokenHourMatch = RegExp(
      r'\b(?<hour>twelve|eleven|ten|nine|eight|seven|six|five|four|three|two|one)'
      r"\s+(?:o[’']?clock|oclock|o\s+clock|of\s+the\s+clock)"
      r'\s+(?:(?:in\s+the|at)\s+)?(?<period>morning|afternoon|evening|night|a\.?m\.?|p\.?m\.?)\b',
      caseSensitive: false,
    ).firstMatch(normalized);
    if (spokenHourMatch != null) {
      final hour = _parseSpokenNumber(spokenHourMatch.namedGroup('hour')!);
      final period = spokenHourMatch.namedGroup('period')!.replaceAll('.', '');
      if (hour == null) return null;
      return _formatSpokenTime(hour, 0, period);
    }

    final amPmMatch = RegExp(
      r'\b([01]?\d)[:.](\d{2})\s*(a\.?m\.?|p\.?m\.?)\b',
      caseSensitive: false,
    ).firstMatch(normalized);
    if (amPmMatch != null) {
      var hour = int.parse(amPmMatch.group(1)!);
      final minute = int.parse(amPmMatch.group(2)!);
      final meridiem = amPmMatch.group(3)!.replaceAll('.', '');
      if (minute > 59) return null;
      if (meridiem.startsWith('p') && hour != 12) hour += 12;
      if (meridiem.startsWith('a') && hour == 12) hour = 0;
      return _formatTime(hour, minute);
    }

    final hourMinuteMatch = RegExp(
      r'\b(?:arrival|expected|exp\.?|due|reaches?|scheduled)\b'
      r'[^\n]{0,35}?\b([01]?\d|2[0-3])\s*(?:hours?|hrs?\.?)'
      r'\s*(\d{1,2})\s*(?:minutes?|mins?)?\b',
      caseSensitive: false,
    ).firstMatch(normalized);
    if (hourMinuteMatch != null) {
      final hour = int.parse(hourMinuteMatch.group(1)!);
      final minute = int.parse(hourMinuteMatch.group(2)!);
      if (minute <= 59) return _formatTime(hour, minute);
    }

    final contextMatch = RegExp(
      r'\b(?:arriv(?:al|e|es|ing)?|expected|exp\.?|due|reaches?|scheduled)\b'
      r'[^\n]{0,35}?\b([01]?\d|2[0-3])[:.](\d{2})\b',
      caseSensitive: false,
    ).firstMatch(normalized);
    final match = contextMatch ??
        RegExp(
          r'\b([01]?\d|2[0-3])[:.](\d{2})\b',
          caseSensitive: false,
        ).firstMatch(normalized);
    if (match == null) return null;

    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    if (minute > 59) return null;
    return _formatTime(hour, minute);
  }

  static String _formatSpokenTime(int hour, int minute, String period) {
    var adjustedHour = hour;
    if (period == 'pm' ||
        period == 'afternoon' ||
        period == 'evening' ||
        (period == 'night' && hour != 12)) {
      if (adjustedHour != 12) adjustedHour += 12;
    } else if ((period == 'am' || period == 'morning') && adjustedHour == 12) {
      adjustedHour = 0;
    } else if (period == 'night' && adjustedHour == 12) {
      adjustedHour = 0;
    }
    return _formatTime(adjustedHour, minute);
  }

  static int? _parseSpokenNumber(String phrase) {
    const values = <String, int>{
      'zero': 0,
      'oh': 0,
      'one': 1,
      'two': 2,
      'three': 3,
      'four': 4,
      'five': 5,
      'six': 6,
      'seven': 7,
      'eight': 8,
      'nine': 9,
      'ten': 10,
      'eleven': 11,
      'twelve': 12,
      'thirteen': 13,
      'fourteen': 14,
      'fifteen': 15,
      'sixteen': 16,
      'seventeen': 17,
      'eighteen': 18,
      'nineteen': 19,
      'twenty': 20,
      'thirty': 30,
      'forty': 40,
      'fifty': 50,
    };

    final words = phrase.split(RegExp(r'[\s-]+'));
    if (words.length == 1) return values[words.single];
    if (words.length == 2) {
      final tens = values[words.first];
      final unit = values[words.last];
      if (tens != null && unit != null && tens >= 20 && unit < 10) {
        return tens + unit;
      }
    }
    return null;
  }

  static String _formatTime(int hour, int minute) {
    return '${hour.toString().padLeft(2, '0')}:'
        '${minute.toString().padLeft(2, '0')}';
  }
}
