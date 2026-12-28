import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/data/services/backup_service.dart';
import 'package:things_clone/data/services/calendar_service.dart';
import 'package:things_clone/data/services/notification_service.dart';
import 'package:things_clone/data/services/platform_bridge_service.dart';
import 'package:things_clone/data/services/seed_service.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final platformBridgeProvider = Provider<PlatformBridgeService>((ref) {
  return PlatformBridgeService();
});

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService(
    platformBridge: ref.watch(platformBridgeProvider),
  );
});

final calendarServiceProvider = Provider<CalendarService>((ref) {
  return CalendarService();
});

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(ref.watch(appDatabaseProvider));
});

final seedServiceProvider = Provider<SeedService>((ref) {
  return SeedService(ref.watch(appDatabaseProvider));
});
