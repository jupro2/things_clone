import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/data/services/calendar_service.dart';
import 'package:things_clone/providers/database_provider.dart';
import 'package:things_clone/providers/ui_state_providers.dart';

class CalendarSnapshot {
  final bool supported;
  final bool hasPermission;
  final List<DeviceCalendarEvent> events;

  const CalendarSnapshot({
    this.supported = false,
    this.hasPermission = false,
    this.events = const [],
  });

  List<DeviceCalendarEvent> eventsForDay(DateTime day) {
    return events.where((e) => e.occursOn(day)).toList();
  }
}

/// Fetches read-only Android system calendar events for the next 10 days.
final calendarSnapshotProvider = FutureProvider<CalendarSnapshot>((ref) async {
  final enabled = ref.watch(showCalendarEventsProvider);
  final today = ref.watch(currentDayProvider);
  ref.watch(calendarRefreshTickProvider);

  final service = ref.watch(calendarServiceProvider);
  if (!enabled || !service.isSupported) {
    return const CalendarSnapshot(supported: false);
  }

  final granted = await service.hasPermission();
  if (!granted) {
    return const CalendarSnapshot(supported: true, hasPermission: false);
  }

  final start = today.subtract(const Duration(days: 1));
  final end = today.add(const Duration(days: 10));
  final events = await service.fetchEvents(start: start, end: end);
  return CalendarSnapshot(
    supported: true,
    hasPermission: true,
    events: events,
  );
});
