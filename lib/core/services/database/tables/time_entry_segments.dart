import 'package:drift/drift.dart';

import 'time_entries.dart';

class TimeEntrySegments extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Stable identifier used to synchronize this segment across devices.
  TextColumn get syncId => text().nullable()();

  /// Firebase Authentication UID that owns this segment.
  TextColumn get userId => text()();

  /// Local Task ID.
  IntColumn get taskId => integer()();

  /// Stable identifier of the session this segment belongs to.
  TextColumn get sessionSyncId => text().nullable()();

  /// Local parent TimeEntry ID.
  IntColumn get timeEntryId =>
      integer().nullable().references(TimeEntries, #id)();

  /// Exact start of this continuous tracking segment.
  DateTimeColumn get startedAt => dateTime()();

  /// Exact end of this continuous tracking segment.
  DateTimeColumn get endedAt => dateTime()();

  /// Actual tracked duration, excluding paused time.
  IntColumn get durationSeconds => integer()();
}
