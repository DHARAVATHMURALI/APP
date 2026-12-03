import 'package:flutter_test/flutter_test.dart';

import 'package:suraksha_voice/models/train_announcement.dart';
import 'package:suraksha_voice/providers/announcement_provider.dart';
import 'package:suraksha_voice/utils/announcement_queue_details_parser.dart';

void main() {
  test('reads a train platform from its announcement text', () {
    final train = TrainAnnouncementResponse.fromJson({
      'train_number': '12345',
      'train_name': 'Origin - Destination',
      'station_code': 'ABC',
      'schedule_date': '2026-11-20T00:00:00.000',
      'created_at': '2026-11-20T00:00:00.000',
      'updated_at': '2026-11-20T00:00:00.000',
      'i18n': {
        'arrival': {
          'eng': {'text': 'Train arriving on platform 5'},
        },
      },
    });

    expect(AnnouncementProvider().platformNumberFor(train), 5);
  });

  test('extracts arrival time from text-only arrival announcement', () {
    final train = TrainAnnouncementResponse.fromJson({
      'train_number': '12345',
      'train_name': 'Origin - Destination',
      'station_code': 'ABC',
      'schedule_date': '2026-11-20T00:00:00.000',
      'created_at': '2026-11-20T00:00:00.000',
      'updated_at': '2026-11-20T00:00:00.000',
      'i18n': {
        'arrival': {
          'eng': {'text': 'Expected arrival at 18:25'},
        },
      },
    });

    final arrivalTexts =
        train.arrival!.values.map((content) => content.textMsg);
    final details = AnnouncementQueueDetailsParser.parse(
      arrivalTexts,
      arrivalTexts: arrivalTexts,
    );

    expect(details.arrivalTime, '18:25');
  });

  test('converts spoken arrival time and afternoon into numeric time', () {
    final details = AnnouncementQueueDetailsParser.parse(
      ['Train will arrive at twelve forty in the afternoon'],
      arrivalTexts: ['Train will arrive at twelve forty in the afternoon'],
    );

    expect(details.arrivalTime, '12:40');
  });

  test('converts spoken afternoon hours into 24-hour time', () {
    final details = AnnouncementQueueDetailsParser.parse(
      ['Expected arrival at five thirty in the afternoon'],
      arrivalTexts: ['Expected arrival at five thirty in the afternoon'],
    );

    expect(details.arrivalTime, '17:30');
  });

  test('converts one o’clock in the afternoon to an exact hour', () {
    final details = AnnouncementQueueDetailsParser.parse(
      ["Arrival at one o'clock in the afternoon"],
      arrivalTexts: ["Arrival at one o'clock in the afternoon"],
    );

    expect(details.arrivalTime, '13:00');
  });

  test('converts two o clock in the evening to an exact hour', () {
    final details = AnnouncementQueueDetailsParser.parse(
      ['Arrival at two o clock in the evening'],
      arrivalTexts: ['Arrival at two o clock in the evening'],
    );

    expect(details.arrivalTime, '14:00');
  });

  test('converts twelve o’clock at night to midnight', () {
    final details = AnnouncementQueueDetailsParser.parse(
      ["Arrival at twelve o'clock at night"],
      arrivalTexts: ["Arrival at twelve o'clock at night"],
    );

    expect(details.arrivalTime, '00:00');
  });
}
