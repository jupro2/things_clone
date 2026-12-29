import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:things_clone/data/models/ticktick_models.dart';
import 'package:things_clone/data/models/vps_sync_models.dart';

class ReminderSettings {
  final bool strongAlarmMode;
  final bool morningBriefingEnabled;
  final int morningHour;
  final int morningMinute;
  final bool eveningBriefingEnabled;
  final int eveningHour;
  final int eveningMinute;
  final bool deadlineAlertEnabled;
  final bool persistentTodayBarEnabled;

  const ReminderSettings({
    this.strongAlarmMode = true,
    this.morningBriefingEnabled = true,
    this.morningHour = 8,
    this.morningMinute = 30,
    this.eveningBriefingEnabled = true,
    this.eveningHour = 19,
    this.eveningMinute = 30,
    this.deadlineAlertEnabled = true,
    this.persistentTodayBarEnabled = false,
  });

  TimeOfDay get morningTime =>
      TimeOfDay(hour: morningHour, minute: morningMinute);
  TimeOfDay get eveningTime =>
      TimeOfDay(hour: eveningHour, minute: eveningMinute);

  ReminderSettings copyWith({
    bool? strongAlarmMode,
    bool? morningBriefingEnabled,
    int? morningHour,
    int? morningMinute,
    bool? eveningBriefingEnabled,
    int? eveningHour,
    int? eveningMinute,
    bool? deadlineAlertEnabled,
    bool? persistentTodayBarEnabled,
  }) {
    return ReminderSettings(
      strongAlarmMode: strongAlarmMode ?? this.strongAlarmMode,
      morningBriefingEnabled:
          morningBriefingEnabled ?? this.morningBriefingEnabled,
      morningHour: morningHour ?? this.morningHour,
      morningMinute: morningMinute ?? this.morningMinute,
      eveningBriefingEnabled:
          eveningBriefingEnabled ?? this.eveningBriefingEnabled,
      eveningHour: eveningHour ?? this.eveningHour,
      eveningMinute: eveningMinute ?? this.eveningMinute,
      deadlineAlertEnabled: deadlineAlertEnabled ?? this.deadlineAlertEnabled,
      persistentTodayBarEnabled:
          persistentTodayBarEnabled ?? this.persistentTodayBarEnabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'strongAlarmMode': strongAlarmMode,
        'morningBriefingEnabled': morningBriefingEnabled,
        'morningHour': morningHour,
        'morningMinute': morningMinute,
        'eveningBriefingEnabled': eveningBriefingEnabled,
        'eveningHour': eveningHour,
        'eveningMinute': eveningMinute,
        'deadlineAlertEnabled': deadlineAlertEnabled,
        'persistentTodayBarEnabled': persistentTodayBarEnabled,
      };

  factory ReminderSettings.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const ReminderSettings();
    return ReminderSettings(
      strongAlarmMode: json['strongAlarmMode'] as bool? ?? true,
      morningBriefingEnabled: json['morningBriefingEnabled'] as bool? ?? true,
      morningHour: json['morningHour'] as int? ?? 8,
      morningMinute: json['morningMinute'] as int? ?? 30,
      eveningBriefingEnabled: json['eveningBriefingEnabled'] as bool? ?? true,
      eveningHour: json['eveningHour'] as int? ?? 19,
      eveningMinute: json['eveningMinute'] as int? ?? 30,
      deadlineAlertEnabled: json['deadlineAlertEnabled'] as bool? ?? true,
      persistentTodayBarEnabled:
          json['persistentTodayBarEnabled'] as bool? ?? false,
    );
  }
}

/// Lightweight local JSON settings persistence (zero extra native plugins).
class SettingsStorage {
  static Future<File?> _settingsFile() async {
    try {
      final dir = await getApplicationSupportDirectory();
      return File(p.join(dir.path, 'things_settings.json'));
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> _readMap() async {
    try {
      final file = await _settingsFile();
      if (file == null || !await file.exists()) return {};
      return jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  static Future<void> _writeKey(String key, dynamic value) async {
    try {
      final file = await _settingsFile();
      if (file == null) return;
      final map = await _readMap();
      map[key] = value;
      await file.writeAsString(jsonEncode(map));
    } catch (_) {
      // Safe no-op in headless test environments
    }
  }

  static Future<ThemeMode> loadThemeMode() async {
    final map = await _readMap();
    final raw = map['themeMode'] as String?;
    return ThemeMode.values.firstWhere(
      (m) => m.name == raw,
      orElse: () => ThemeMode.light,
    );
  }

  static Future<void> saveThemeMode(ThemeMode mode) =>
      _writeKey('themeMode', mode.name);

  static Future<bool> loadShowCalendarEvents() async {
    final map = await _readMap();
    return map['showCalendarEvents'] as bool? ?? true;
  }

  static Future<void> saveShowCalendarEvents(bool enabled) =>
      _writeKey('showCalendarEvents', enabled);

  static Future<TickTickConfig> loadTickTickConfig() async {
    final map = await _readMap();
    return TickTickConfig.fromJson(map['ticktick'] as Map<String, dynamic>?);
  }

  static Future<void> saveTickTickConfig(TickTickConfig config) =>
      _writeKey('ticktick', config.toJson());

  static Future<ReminderSettings> loadReminderSettings() async {
    final map = await _readMap();
    return ReminderSettings.fromJson(map['reminders'] as Map<String, dynamic>?);
  }

  static Future<void> saveReminderSettings(ReminderSettings settings) =>
      _writeKey('reminders', settings.toJson());

  static Future<VpsSyncConfig> loadVpsSyncConfig() async {
    final map = await _readMap();
    return VpsSyncConfig.fromJson(map['vpsSync'] as Map<String, dynamic>?);
  }

  static Future<void> saveVpsSyncConfig(VpsSyncConfig config) =>
      _writeKey('vpsSync', config.toJson());
}
