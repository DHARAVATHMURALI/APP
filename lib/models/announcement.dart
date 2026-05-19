enum Priority { high, medium, low }

enum AnnouncementType { delay, arrival, departure, platformChange, general }

extension PriorityExt on Priority {
  String get displayName {
    switch (this) {
      case Priority.high:
        return 'HIGH';
      case Priority.medium:
        return 'MEDIUM';
      case Priority.low:
        return 'LOW';
    }
  }

  int get level {
    switch (this) {
      case Priority.high:
        return 3;
      case Priority.medium:
        return 2;
      case Priority.low:
        return 1;
    }
  }
}

extension AnnouncementTypeExt on AnnouncementType {
  String get displayName {
    switch (this) {
      case AnnouncementType.delay:
        return 'Delay';
      case AnnouncementType.arrival:
        return 'Arrival';
      case AnnouncementType.departure:
        return 'Departure';
      case AnnouncementType.platformChange:
        return 'Platform Change';
      case AnnouncementType.general:
        return 'General';
    }
  }
}

class Announcement {
  final String id;
  final String trainNumber;
  final String trainName;
  final String platform;
  final AnnouncementType type;
  final String message;
  final String audioUrl;
  final Priority priority;
  final DateTime timestamp;
  final bool isPlayed;
  final bool isDone;

  const Announcement({
    required this.id,
    required this.trainNumber,
    required this.trainName,
    required this.platform,
    required this.type,
    required this.message,
    required this.audioUrl,
    required this.priority,
    required this.timestamp,
    this.isPlayed = false,
    this.isDone = false,
  });

  Announcement copyWith({
    bool? isPlayed,
    bool? isDone,
  }) {
    return Announcement(
      id: id,
      trainNumber: trainNumber,
      trainName: trainName,
      platform: platform,
      type: type,
      message: message,
      audioUrl: audioUrl,
      priority: priority,
      timestamp: timestamp,
      isPlayed: isPlayed ?? this.isPlayed,
      isDone: isDone ?? this.isDone,
    );
  }
}
