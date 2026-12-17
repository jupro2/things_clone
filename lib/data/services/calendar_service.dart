import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:things_clone/core/utils/date_utils.dart';

class DeviceCalendarEvent {
  final String id;
  final String title;
  final DateTime start;
  final DateTime end;
  final bool allDay;
  final Color color;
  final String calendarName;

  const DeviceCalendarEvent({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    required this.allDay,
    required this.color,
    required this.calendarName,
  });

  /// Checks whether this event occurs on the given local [day].
  bool occursOn(DateTime day) {
    final dayStart = ThingsDateUtils.dateOnly(day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    if (allDay) {
      // Android CalendarContract stores all-day events as UTC midnight.
      final utcStart = start.toUtc();
      final localStart = DateTime(utcStart.year, utcStart.month, utcStart.day);
      final utcEnd = end.toUtc();
      final localEnd = DateTime(utcEnd.year, utcEnd.month, utcEnd.day);
      return !dayStart.isBefore(localStart) && dayStart.isBefore(localEnd);
    }
    return start.isBefore(dayEnd) && end.isAfter(dayStart);
  }
}

/// Offline read-only bridge to Android's CalendarContract.Instances.
class CalendarService {
  static const _channel = MethodChannel('com.local.things_clone/calendar');

  bool get isSupported => !kIsWeb && Platform.isAndroid;

  Future<bool> hasPermission() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('hasPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestPermission() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('requestPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<List<DeviceCalendarEvent>> fetchEvents({
    required DateTime start,
    required DateTime end,
  }) async {
    if (!isSupported) return const [];
    try {
      final rawList = await _channel.invokeMethod<List<dynamic>>(
        'getEvents',
        {
          'startMillis': start.millisecondsSinceEpoch,
          'endMillis': end.millisecondsSinceEpoch,
        },
      );
      if (rawList == null) return const [];
      return rawList.whereType<Map<dynamic, dynamic>>().map((m) {
        final startMs = (m['startMillis'] as num?)?.toInt() ?? 0;
        final endMs = (m['endMillis'] as num?)?.toInt() ?? startMs;
        final colorInt = (m['color'] as num?)?.toInt() ?? 0xFF2E7CF6;
        return DeviceCalendarEvent(
          id: m['id']?.toString() ?? '',
          title: m['title']?.toString() ?? '',
          start: DateTime.fromMillisecondsSinceEpoch(startMs),
          end: DateTime.fromMillisecondsSinceEpoch(endMs),
          allDay: m['allDay'] == true,
          color: Color(colorInt | 0xFF000000),
          calendarName: m['calendarName']?.toString() ?? '',
        );
      }).toList();
    } catch (_) {
      return const [];
    }
  }
}
