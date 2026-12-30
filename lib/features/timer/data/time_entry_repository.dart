import 'package:drift/drift.dart';
import '../../../core/services/database/app_database.dart';
import '../../../core/sync/sync_status.dart';
import '../domain/history_entry.dart';
import '../domain/time_summary.dart';
import '../domain/recently_tracked_task.dart';
import '../../home/domain/today_time_stats.dart';
import '../domain/time_entry_with_segments.dart';
import 'package:uuid/uuid.dart';

class TimeEntryRepository {
  final AppDatabase database;
  TimeEntryRepository(this.database);
  Future<TimeEntry> createTimeEntry({
    required int taskId,
    required String syncId,
    required String userId,
    required DateTime startedAt,
    required DateTime endedAt,
    required int durationSeconds,
  }) async {
    final now = DateTime.now();
    final id = await database
        .into(database.timeEntries)
        .insert(
          TimeEntriesCompanion.insert(
            syncId: syncId,
            userId: userId,
            taskId: taskId,
            startedAt: startedAt,
            endedAt: Value(endedAt),
            durationSeconds: Value(durationSeconds),
            createdAt: now,
            updatedAt: now,
            source: const Value('tracked'),
            syncStatus: SyncStatus.pendingCreate.name,
          ),
        );
    return (database.select(
      database.timeEntries,
    )..where((entry) => entry.id.equals(id))).getSingle();
  }

  Future<List<TimeEntry>> getEntriesForUser(String userId) {
    return (database.select(database.timeEntries)
          ..where(
            (entry) => entry.userId.equals(userId) & entry.deletedAt.isNull(),
          )
          ..orderBy([
            (entry) => OrderingTerm(
              expression: entry.startedAt,
              mode: OrderingMode.desc,
            ),
          ]))
        .get();
  }

  Future<List<TimeEntry>> getEntriesForTask({
    required String userId,
    required int taskId,
  }) {
    return (database.select(database.timeEntries)
          ..where(
            (entry) =>
                entry.userId.equals(userId) &
                entry.taskId.equals(taskId) &
                entry.deletedAt.isNull(),
          )
          ..orderBy([
            (entry) => OrderingTerm(
              expression: entry.startedAt,
              mode: OrderingMode.desc,
            ),
          ]))
        .get();
  }

  Future<List<TimeEntry>> getEntriesBetween({
    required String userId,
    required DateTime start,
    required DateTime end,
  }) {
    return (database.select(database.timeEntries)
          ..where(
            (entry) =>
                entry.userId.equals(userId) &
                entry.startedAt.isBiggerOrEqualValue(start) &
                entry.startedAt.isSmallerThanValue(end) &
                entry.deletedAt.isNull(),
          )
          ..orderBy([
            (entry) => OrderingTerm(
              expression: entry.startedAt,
              mode: OrderingMode.desc,
            ),
          ]))
        .get();
  }

  Future<int> getTotalDurationForTask({
    required String userId,
    required int taskId,
  }) async {
    final entries = await getEntriesForTask(userId: userId, taskId: taskId);
    return entries.fold<int>(
      0,
      (total, entry) => total + (entry.durationSeconds ?? 0),
    );
  }

  Future<List<TimeEntry>> getPendingSyncEntries(String userId) {
    return (database.select(database.timeEntries)..where(
          (entry) =>
              entry.userId.equals(userId) &
              entry.syncStatus.isNotValue(SyncStatus.synced.name),
        ))
        .get();
  }

  Future<void> markTimeEntryAsSynced(int id) {
    return (database.update(database.timeEntries)
          ..where((entry) => entry.id.equals(id)))
        .write(TimeEntriesCompanion(syncStatus: Value(SyncStatus.synced.name)));
  }

  Future<List<HistoryEntry>> getHistoryForUser(String userId) async {
    final query = database.select(database.timeEntries).join([
      leftOuterJoin(
        database.tasks,
        database.tasks.id.equalsExp(database.timeEntries.taskId),
      ),
    ]);

    query.where(
      database.timeEntries.userId.equals(userId) &
          database.timeEntries.deletedAt.isNull(),
    );

    query.orderBy([
      OrderingTerm(
        expression: database.timeEntries.startedAt,
        mode: OrderingMode.desc,
      ),
    ]);

    final rows = await query.get();

    return rows.map((row) {
      final entry = row.readTable(database.timeEntries);
      final task = row.readTableOrNull(database.tasks);

      return HistoryEntry(
        taskId: entry.taskId,
        taskName: task?.name ?? 'Deleted task',
        startedAt: entry.startedAt,
        endedAt: entry.endedAt,
        durationSeconds: entry.durationSeconds ?? 0,
      );
    }).toList();
  }

  Future<TimeSummary> getSummaryBetween({
    required String userId,
    required DateTime start,
    required DateTime end,
  }) async {
    final entries = await getEntriesBetween(
      userId: userId,
      start: start,
      end: end,
    );

    final totalSeconds = entries.fold<int>(
      0,
      (total, entry) => total + (entry.durationSeconds ?? 0),
    );

    return TimeSummary(
      totalSeconds: totalSeconds,
      sessionCount: entries.length,
    );
  }

  Future<Map<int, TimeSummary>> getSummariesForTasks({
    required String userId,
    required DateTime start,
    required DateTime end,
  }) async {
    final entries = await getEntriesBetween(
      userId: userId,
      start: start,
      end: end,
    );

    final grouped = <int, List<TimeEntry>>{};

    for (final entry in entries) {
      grouped.putIfAbsent(entry.taskId, () => []).add(entry);
    }

    return {
      for (final entry in grouped.entries)
        entry.key: TimeSummary(
          totalSeconds: entry.value.fold<int>(
            0,
            (total, timeEntry) => total + (timeEntry.durationSeconds ?? 0),
          ),
          sessionCount: entry.value.length,
        ),
    };
  }

  Future<TimeEntry?> getTimeEntryBySyncId(String syncId) {
    return (database.select(
      database.timeEntries,
    )..where((entry) => entry.syncId.equals(syncId))).getSingleOrNull();
  }

  Future<void> insertRemoteTimeEntry({
    required String syncId,
    required String userId,
    required int taskId,
    required DateTime startedAt,
    required DateTime? endedAt,
    required String source,
    required int? durationSeconds,
    required DateTime createdAt,
    required DateTime updatedAt,
    DateTime? deletedAt,
  }) async {
    await database
        .into(database.timeEntries)
        .insert(
          TimeEntriesCompanion.insert(
            syncId: syncId,
            userId: userId,
            taskId: taskId,
            startedAt: startedAt,
            endedAt: Value(endedAt),
            durationSeconds: Value(durationSeconds),
            createdAt: createdAt,
            updatedAt: updatedAt,
            source: Value(source),
            syncStatus: SyncStatus.synced.name,
            deletedAt: Value(deletedAt),
          ),
        );
  }

  Future<void> updateFromRemote({
    required int id,
    required int taskId,
    required DateTime startedAt,
    required DateTime? endedAt,
    required int? durationSeconds,
    required DateTime createdAt,
    required DateTime updatedAt,
    required String source,
    DateTime? deletedAt,
  }) async {
    await (database.update(
      database.timeEntries,
    )..where((entry) => entry.id.equals(id))).write(
      TimeEntriesCompanion(
        taskId: Value(taskId),
        startedAt: Value(startedAt),
        endedAt: Value(endedAt),
        durationSeconds: Value(durationSeconds),
        createdAt: Value(createdAt),
        updatedAt: Value(updatedAt),
        source: Value(source),
        deletedAt: Value(deletedAt),
        syncStatus: Value(SyncStatus.synced.name),
      ),
    );
  }

  Future<List<RecentlyTrackedTask>> getRecentlyTrackedTasks({
    required String userId,
    int limit = 3,
  }) async {
    final query = database.select(database.timeEntries).join([
      leftOuterJoin(
        database.tasks,
        database.tasks.id.equalsExp(database.timeEntries.taskId),
      ),
    ]);

    query
      ..where(
        database.timeEntries.userId.equals(userId) &
            database.timeEntries.deletedAt.isNull(),
      )
      ..orderBy([
        OrderingTerm(
          expression: database.timeEntries.startedAt,
          mode: OrderingMode.desc,
        ),
      ]);

    final rows = await query.get();

    final grouped = <int, RecentlyTrackedTask>{};

    for (final row in rows) {
      final entry = row.readTable(database.timeEntries);
      final task = row.readTableOrNull(database.tasks);

      final existing = grouped[entry.taskId];

      if (existing == null) {
        grouped[entry.taskId] = RecentlyTrackedTask(
          taskId: entry.taskId,
          taskName: task?.name ?? 'Deleted task',
          category: task?.category ?? 'work',
          lastTrackedAt: entry.startedAt,
          totalDurationSeconds: entry.durationSeconds ?? 0,
          sessionCount: 1,
        );
      } else {
        grouped[entry.taskId] = RecentlyTrackedTask(
          taskId: existing.taskId,
          taskName: existing.taskName,
          category: existing.category,
          lastTrackedAt: existing.lastTrackedAt,
          totalDurationSeconds:
              existing.totalDurationSeconds + (entry.durationSeconds ?? 0),
          sessionCount: existing.sessionCount + 1,
        );
      }
    }

    return grouped.values.take(limit).toList();
  }

  Future<void> createTimeEntrySegment({
    required String userId,
    required int taskId,
    required String sessionSyncId,
    required String syncId,
    required DateTime startedAt,
    required DateTime endedAt,
    required int durationSeconds,
  }) async {
    if (durationSeconds <= 0) return;

    await database
        .into(database.timeEntrySegments)
        .insert(
          TimeEntrySegmentsCompanion.insert(
            syncId: Value(syncId),
            userId: userId,
            taskId: taskId,
            sessionSyncId: Value(sessionSyncId),
            startedAt: startedAt,
            endedAt: endedAt,
            durationSeconds: durationSeconds,
          ),
        );
  }

  Future<TimeEntry> completeTimeEntry({
    required int taskId,
    required String syncId,
    required String userId,
    required DateTime startedAt,
    required DateTime endedAt,
    required int durationSeconds,
    DateTime? segmentStartedAt,
    int segmentDurationSeconds = 0,
  }) async {
    final now = DateTime.now();
    late int id;
    final segmentSyncId =
        'segment-${Uuid().v4()}'; // Generate a unique sync ID for the segment.

    await database.transaction(() async {
      // Save the final continuous segment, if the timer was running.
      if (segmentStartedAt != null && segmentDurationSeconds > 0) {
        await createTimeEntrySegment(
          userId: userId,
          taskId: taskId,
          syncId: segmentSyncId,
          sessionSyncId: syncId,
          startedAt: segmentStartedAt,
          endedAt: endedAt,
          durationSeconds: segmentDurationSeconds,
        );
      }

      // Create the completed parent session.
      id = await database
          .into(database.timeEntries)
          .insert(
            TimeEntriesCompanion.insert(
              syncId: syncId,
              userId: userId,
              taskId: taskId,
              startedAt: startedAt,
              endedAt: Value(endedAt),
              durationSeconds: Value(durationSeconds),
              createdAt: now,
              source: const Value('tracked'),
              updatedAt: now,
              syncStatus: SyncStatus.pendingCreate.name,
            ),
          );

      // Attach every segment belonging to this session.
      await (database.update(database.timeEntrySegments)..where(
            (segment) =>
                segment.userId.equals(userId) &
                segment.sessionSyncId.equals(syncId),
          ))
          .write(TimeEntrySegmentsCompanion(timeEntryId: Value(id)));
    });

    return (database.select(
      database.timeEntries,
    )..where((entry) => entry.id.equals(id))).getSingle();
  }

  Future<TodayTimeStats> getTodayStats({
    required String userId,
    required DateTime now,
    required DateTime dayStart,
    DateTime? runningSegmentStartedAt,
  }) async {
    final hourlySeconds = List<int>.filled(24, 0);

    // Add the overlapping duration of an interval to the correct hours.
    void addInterval(DateTime intervalStart, DateTime intervalEnd) {
      final start = intervalStart.isBefore(dayStart) ? dayStart : intervalStart;

      final end = intervalEnd.isAfter(now) ? now : intervalEnd;

      if (!end.isAfter(start)) return;

      for (var hour = 0; hour < 24; hour++) {
        final hourStart = dayStart.add(Duration(hours: hour));
        final hourEnd = hourStart.add(const Duration(hours: 1));

        final overlapStart = start.isAfter(hourStart) ? start : hourStart;

        final overlapEnd = end.isBefore(hourEnd) ? end : hourEnd;

        if (overlapEnd.isAfter(overlapStart)) {
          hourlySeconds[hour] += overlapEnd.difference(overlapStart).inSeconds;
        }
      }
    }

    // 1. Retrieve persisted tracking segments.
    final segmentQuery = database.select(database.timeEntrySegments).join([
      innerJoin(
        database.timeEntries,
        database.timeEntries.id.equalsExp(
          database.timeEntrySegments.timeEntryId,
        ),
      ),
    ]);

    segmentQuery.where(
      database.timeEntrySegments.userId.equals(userId) &
          database.timeEntrySegments.startedAt.isSmallerThanValue(now) &
          database.timeEntrySegments.endedAt.isBiggerThanValue(dayStart) &
          database.timeEntries.deletedAt.isNull(),
    );

    final segmentRows = await segmentQuery.get();

    final segments = segmentRows
        .map((row) => row.readTable(database.timeEntrySegments))
        .toList();

    for (final segment in segments) {
      addInterval(segment.startedAt, segment.endedAt);
    }

    // 2. Retrieve manual entries.
    final manualEntries =
        await (database.select(database.timeEntries)..where(
              (entry) =>
                  entry.userId.equals(userId) &
                  entry.source.equals('manual') &
                  entry.deletedAt.isNull() &
                  entry.startedAt.isSmallerThanValue(now) &
                  entry.endedAt.isNotNull() &
                  entry.endedAt.isBiggerThanValue(dayStart),
            ))
            .get();

    for (final entry in manualEntries) {
      final end = entry.endedAt;

      if (end == null) continue;

      addInterval(entry.startedAt, end);
    }

    // 3. Include the currently running segment.
    // It has not yet been persisted as a completed segment.
    if (runningSegmentStartedAt != null) {
      addInterval(runningSegmentStartedAt, now);
    }

    return TodayTimeStats(
      totalSeconds: hourlySeconds.fold<int>(0, (sum, seconds) => sum + seconds),
      hourlySeconds: hourlySeconds,
    );
  }

  Future<TimeEntryWithSegments?> getTimeEntryWithSegments({
    required int entryId,
    required String userId,
  }) async {
    // Retrieve only an active session owned by this user.
    final entry =
        await (database.select(database.timeEntries)..where(
              (e) =>
                  e.id.equals(entryId) &
                  e.userId.equals(userId) &
                  e.deletedAt.isNull(),
            ))
            .getSingleOrNull();

    if (entry == null) return null;

    // Retrieve segments linked to this session.
    final segments =
        await (database.select(database.timeEntrySegments)
              ..where(
                (segment) =>
                    segment.timeEntryId.equals(entryId) &
                    segment.userId.equals(userId),
              )
              ..orderBy([
                (segment) => OrderingTerm(
                  expression: segment.startedAt,
                  mode: OrderingMode.asc,
                ),
              ]))
            .get();

    return TimeEntryWithSegments(entry: entry, segments: segments);
  }

  Future<bool> softDeleteTimeEntry({
    required int entryId,
    required String userId,
  }) async {
    final now = DateTime.now();

    final updatedRows =
        await (database.update(database.timeEntries)..where(
              (entry) =>
                  entry.id.equals(entryId) &
                  entry.userId.equals(userId) &
                  entry.deletedAt.isNull(),
            ))
            .write(
              TimeEntriesCompanion(
                deletedAt: Value(now),
                updatedAt: Value(now),
                syncStatus: Value(SyncStatus.pendingDelete.name),
              ),
            );

    return updatedRows > 0;
  }

  Future<TimeEntry> createManualTimeEntry({
    required int taskId,
    required String syncId,
    required String userId,
    required DateTime startedAt,
    required DateTime endedAt,
  }) async {
    if (!endedAt.isAfter(startedAt)) {
      throw ArgumentError('End time must be after start time.');
    }

    final now = DateTime.now();
    final durationSeconds = endedAt.difference(startedAt).inSeconds;

    final id = await database
        .into(database.timeEntries)
        .insert(
          TimeEntriesCompanion.insert(
            syncId: syncId,
            userId: userId,
            taskId: taskId,
            source: const Value('manual'),
            startedAt: startedAt,
            endedAt: Value(endedAt),
            durationSeconds: Value(durationSeconds),
            createdAt: now,
            updatedAt: now,
            syncStatus: SyncStatus.pendingCreate.name,
          ),
        );

    return (database.select(
      database.timeEntries,
    )..where((entry) => entry.id.equals(id))).getSingle();
  }

  Future<bool> updateManualTimeEntry({
    required int entryId,
    required String userId,
    required DateTime startedAt,
    required DateTime endedAt,
  }) async {
    if (!endedAt.isAfter(startedAt)) {
      throw ArgumentError('End time must be after start time.');
    }

    final durationSeconds = endedAt.difference(startedAt).inSeconds;

    final updatedRows =
        await (database.update(database.timeEntries)..where(
              (entry) =>
                  entry.id.equals(entryId) &
                  entry.userId.equals(userId) &
                  entry.source.equals('manual') &
                  entry.deletedAt.isNull(),
            ))
            .write(
              TimeEntriesCompanion(
                startedAt: Value(startedAt),
                endedAt: Value(endedAt),
                durationSeconds: Value(durationSeconds),
                updatedAt: Value(DateTime.now()),
                syncStatus: Value(SyncStatus.pendingUpdate.name),
              ),
            );

    return updatedRows > 0;
  }

  Future<List<TimeEntrySegment>> getSegmentsForSession({
    required String userId,
    required String sessionSyncId,
  }) {
    return (database.select(database.timeEntrySegments)
          ..where(
            (segment) =>
                segment.userId.equals(userId) &
                segment.sessionSyncId.equals(sessionSyncId),
          )
          ..orderBy([
            (segment) => OrderingTerm(
              expression: segment.startedAt,
              mode: OrderingMode.asc,
            ),
          ]))
        .get();
  }

  Future<TimeEntrySegment?> getSegmentBySyncId(String syncId) {
    return (database.select(
      database.timeEntrySegments,
    )..where((segment) => segment.syncId.equals(syncId))).getSingleOrNull();
  }

  Future<void> upsertRemoteTimeEntrySegment({
    required String syncId,
    required String userId,
    required int taskId,
    required String sessionSyncId,
    required int timeEntryId,
    required DateTime startedAt,
    required DateTime endedAt,
    required int durationSeconds,
  }) async {
    final existing = await getSegmentBySyncId(syncId);

    final companion = TimeEntrySegmentsCompanion(
      syncId: Value(syncId),
      userId: Value(userId),
      taskId: Value(taskId),
      sessionSyncId: Value(sessionSyncId),
      timeEntryId: Value(timeEntryId),
      startedAt: Value(startedAt),
      endedAt: Value(endedAt),
      durationSeconds: Value(durationSeconds),
    );

    if (existing == null) {
      await database
          .into(database.timeEntrySegments)
          .insert(
            TimeEntrySegmentsCompanion.insert(
              syncId: Value(syncId),
              userId: userId,
              taskId: taskId,
              sessionSyncId: Value(sessionSyncId),
              timeEntryId: Value(timeEntryId),
              startedAt: startedAt,
              endedAt: endedAt,
              durationSeconds: durationSeconds,
            ),
          );
    } else {
      await (database.update(
        database.timeEntrySegments,
      )..where((segment) => segment.id.equals(existing.id))).write(companion);
    }
  }

  Future<void> deleteSegmentsForSession({
    required String userId,
    required String sessionSyncId,
  }) async {
    await (database.delete(database.timeEntrySegments)..where(
          (segment) =>
              segment.userId.equals(userId) &
              segment.sessionSyncId.equals(sessionSyncId),
        ))
        .go();
  }
}
