import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables/tasks.dart';
import 'tables/time_entries.dart';
import 'tables/user_profiles.dart';
import 'tables/active_timers.dart';
import 'tables/time_entry_segments.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [Tasks, TimeEntries, UserProfiles, ActiveTimers, TimeEntrySegments],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 12;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
    },

    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 2) {
        await m.createTable(userProfiles);
      }

      // Phase 1 sync schema.
      if (from < 3) {
        await m.addColumn(tasks, tasks.syncId);
        await m.addColumn(tasks, tasks.userId);
        await m.addColumn(tasks, tasks.updatedAt);
        await m.addColumn(tasks, tasks.syncStatus);
        await m.addColumn(tasks, tasks.deletedAt);
      }

      if (from < 4) {
        await m.addColumn(tasks, tasks.favorite);
      }

      if (from < 5) {
        await m.createTable(activeTimers);
      }

      if (from < 6) {
        await m.addColumn(tasks, tasks.category);
        await m.addColumn(tasks, tasks.color);
        await m.addColumn(tasks, tasks.estimatedDurationSeconds);
      }

      if (from < 7) {
        await m.createTable(timeEntrySegments);
      }

      if (from < 8) {
        await m.addColumn(tasks, tasks.completed);
      }

      if (from < 9) {
        await m.addColumn(activeTimers, activeTimers.sessionSyncId);

        // Preserve existing active timers by assigning each one
        // a unique identifier.
        await customStatement('''
          UPDATE active_timers
          SET session_sync_id = lower(hex(randomblob(16)))
          WHERE session_sync_id IS NULL
        ''');
      }

      if (from < 10) {
        await m.addColumn(timeEntrySegments, timeEntrySegments.sessionSyncId);

        await m.addColumn(timeEntrySegments, timeEntrySegments.timeEntryId);
      }

      if (from < 11) {
        await m.addColumn(timeEntries, timeEntries.source);

        await customStatement('''
    UPDATE time_entries
    SET source = 'tracked'
    WHERE source IS NULL
  ''');
      }
      if (from < 12) {
        await m.addColumn(timeEntrySegments, timeEntrySegments.syncId);

        // Give every existing segment a stable identifier.
        await customStatement('''
    UPDATE time_entry_segments
    SET sync_id = lower(hex(randomblob(16)))
    WHERE sync_id IS NULL
  ''');
      }
    },
  );
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    return driftDatabase(name: 'time_tracker');
  });
}
