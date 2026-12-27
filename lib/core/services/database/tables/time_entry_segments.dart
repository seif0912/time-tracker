import 'package:drift/drift.dart';

import 'time_entries.dart';

class TimeEntrySegments extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Firebase Authentication UID that owns this segment.
  TextColumn get userId => text()();

  /// Local Task ID.
  IntColumn get taskId => integer()();

  /// Stable identifier of the session this segment belongs to.
  /// Nullable to preserve legacy segments.
  TextColumn get sessionSyncId => text().nullable()();

  /// Local parent TimeEntry ID.
  /// Null until the session is completed, or for legacy segments.
  IntColumn get timeEntryId =>
      integer().nullable().references(TimeEntries, #id)();

  /// Exact start of this continuous tracking segment.
  DateTimeColumn get startedAt => dateTime()();

  /// Exact end of this continuous tracking segment.
  DateTimeColumn get endedAt => dateTime()();

  /// Actual tracked duration, excluding paused time.
  IntColumn get durationSeconds => integer()();
}
