import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:things_clone/data/models/ticktick_models.dart';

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

  static Future<ThemeMode> loadThemeMode() async {
    try {
      final file = await _settingsFile();
      if (file == null || !await file.exists()) return ThemeMode.light;
      final map = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final raw = map['themeMode'] as String?;
      return ThemeMode.values.firstWhere(
        (m) => m.name == raw,
        orElse: () => ThemeMode.light,
      );
    } catch (_) {
      return ThemeMode.light;
    }
  }

  static Future<void> saveThemeMode(ThemeMode mode) async {
    try {
      final file = await _settingsFile();
      if (file == null) return;
      Map<String, dynamic> map = {};
      if (await file.exists()) {
        try {
          map = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        } catch (_) {}
      }
      map['themeMode'] = mode.name;
      await file.writeAsString(jsonEncode(map));
    } catch (_) {
      // Safe no-op in headless test environments
    }
  }

  static Future<bool> loadShowCalendarEvents() async {
    try {
      final file = await _settingsFile();
      if (file == null || !await file.exists()) return true;
      final map = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return map['showCalendarEvents'] as bool? ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> saveShowCalendarEvents(bool enabled) async {
    try {
      final file = await _settingsFile();
      if (file == null) return;
      Map<String, dynamic> map = {};
      if (await file.exists()) {
        try {
          map = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        } catch (_) {}
      }
      map['showCalendarEvents'] = enabled;
      await file.writeAsString(jsonEncode(map));
    } catch (_) {}
  }

  static Future<TickTickConfig> loadTickTickConfig() async {
    try {
      final file = await _settingsFile();
      if (file == null || !await file.exists()) return const TickTickConfig();
      final map = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return TickTickConfig.fromJson(map['ticktick'] as Map<String, dynamic>?);
    } catch (_) {
      return const TickTickConfig();
    }
  }

  static Future<void> saveTickTickConfig(TickTickConfig config) async {
    try {
      final file = await _settingsFile();
      if (file == null) return;
      Map<String, dynamic> map = {};
      if (await file.exists()) {
        try {
          map = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        } catch (_) {}
      }
      map['ticktick'] = config.toJson();
      await file.writeAsString(jsonEncode(map));
    } catch (_) {}
  }
}
