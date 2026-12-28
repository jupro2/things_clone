import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/core/utils/date_utils.dart';
import 'package:things_clone/data/services/settings_storage.dart';

/// Tracks which todo item is currently expanded inline as a Things 3 editing card.
class ExpandedTodoNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void expand(String todoId) => state = todoId;
  void collapse() => state = null;
  void toggle(String todoId) {
    state = (state == todoId) ? null : todoId;
  }
}

final expandedTodoIdProvider = NotifierProvider<ExpandedTodoNotifier, String?>(
  ExpandedTodoNotifier.new,
);

/// Tracks active tag filter per screen key (e.g. 'today', 'anytime', projectId).
class TagFilterNotifier extends Notifier<Map<String, String?>> {
  @override
  Map<String, String?> build() => const {};

  void selectTag(String scopeKey, String? tagId) {
    state = {...state, scopeKey: tagId};
  }

  void clear(String scopeKey) {
    final next = {...state};
    next.remove(scopeKey);
    state = next;
  }
}

final tagFilterMapProvider =
    NotifierProvider<TagFilterNotifier, Map<String, String?>>(
  TagFilterNotifier.new,
);

/// Persisted theme mode preference (Light / Dark / System).
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.light;

  Future<void> loadSaved() async {
    final saved = await SettingsStorage.loadThemeMode();
    state = saved;
  }

  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    await SettingsStorage.saveThemeMode(mode);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

/// Tracks whether the Things 3 Magic Plus Button is actively being dragged over a list.
class MagicPlusDraggingNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setDragging(bool value) {
    if (state != value) state = value;
  }
}

final magicPlusDraggingProvider =
    NotifierProvider<MagicPlusDraggingNotifier, bool>(
  MagicPlusDraggingNotifier.new,
);

/// Reactive "today" date-only anchor. Updated on app resume and midnight rollover
/// so Today / Upcoming / Deadline badges refresh automatically across days.
class CurrentDayNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => ThingsDateUtils.today();

  void refreshIfChanged() {
    final nowDay = ThingsDateUtils.today();
    if (!ThingsDateUtils.isSameDay(state, nowDay)) {
      state = nowDay;
    }
  }
}

final currentDayProvider = NotifierProvider<CurrentDayNotifier, DateTime>(
  CurrentDayNotifier.new,
);

/// Multi-select batch editing state for SmartListScreen and ProjectScreen.
class MultiSelectState {
  final bool active;
  final Set<String> selectedIds;

  const MultiSelectState({
    this.active = false,
    this.selectedIds = const {},
  });
}

class MultiSelectNotifier extends Notifier<MultiSelectState> {
  @override
  MultiSelectState build() => const MultiSelectState();

  void enter({String? initialId}) {
    state = MultiSelectState(
      active: true,
      selectedIds: initialId != null ? {initialId} : const {},
    );
  }

  void exit() {
    state = const MultiSelectState();
  }

  void toggle(String id) {
    if (!state.active) return;
    final next = {...state.selectedIds};
    if (next.contains(id)) {
      next.remove(id);
    } else {
      next.add(id);
    }
    state = MultiSelectState(active: true, selectedIds: next);
  }

  void selectAll(Iterable<String> ids) {
    state = MultiSelectState(active: true, selectedIds: ids.toSet());
  }
}

final multiSelectProvider =
    NotifierProvider<MultiSelectNotifier, MultiSelectState>(
  MultiSelectNotifier.new,
);

/// Tracks the todo ID currently being dragged across sections (Today/Evening or Project Headings).
class DraggingTodoNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void start(String todoId) => state = todoId;
  void end() => state = null;
}

final draggingTodoIdProvider = NotifierProvider<DraggingTodoNotifier, String?>(
  DraggingTodoNotifier.new,
);

/// Persisted preference: show read-only system calendar events in Today & Upcoming.
class ShowCalendarEventsNotifier extends Notifier<bool> {
  @override
  bool build() => true;

  Future<void> loadSaved() async {
    state = await SettingsStorage.loadShowCalendarEvents();
  }

  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    await SettingsStorage.saveShowCalendarEvents(enabled);
  }
}

final showCalendarEventsProvider =
    NotifierProvider<ShowCalendarEventsNotifier, bool>(
  ShowCalendarEventsNotifier.new,
);

/// Bump counter to refresh device calendar events after permission grant or app resume.
class CalendarRefreshTickNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

final calendarRefreshTickProvider =
    NotifierProvider<CalendarRefreshTickNotifier, int>(
  CalendarRefreshTickNotifier.new,
);

/// Persisted Android reminder, briefing, deadline alert, and persistent status-bar settings.
class ReminderSettingsNotifier extends Notifier<ReminderSettings> {
  @override
  ReminderSettings build() => const ReminderSettings();

  Future<void> loadSaved() async {
    state = await SettingsStorage.loadReminderSettings();
  }

  Future<void> updateSettings(ReminderSettings next) async {
    state = next;
    await SettingsStorage.saveReminderSettings(next);
  }
}

final reminderSettingsProvider =
    NotifierProvider<ReminderSettingsNotifier, ReminderSettings>(
  ReminderSettingsNotifier.new,
);
