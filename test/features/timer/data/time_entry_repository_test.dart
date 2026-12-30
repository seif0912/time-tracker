import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:time_tracker/core/services/database/app_database.dart';
import 'package:time_tracker/features/timer/data/time_entry_repository.dart';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:time_tracker/core/sync/sync_status.dart';

void main() {
  late AppDatabase database;
  late TimeEntryRepository repository;

  setUp(() {
    database = AppDatabase.forTesting(NativeDatabase.memory());

    repository = TimeEntryRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  group('TimeEntryRepository', () {
    test('createTimeEntry stores a completed entry', () async {
      final startedAt = DateTime(2026, 1, 1, 10, 0, 0);
      final endedAt = DateTime(2026, 1, 1, 10, 2, 0);

      final entry = await repository.createTimeEntry(
        taskId: 1,
        syncId: 'entry-1',
        userId: 'user-1',
        startedAt: startedAt,
        endedAt: endedAt,
        durationSeconds: 120,
      );

      expect(entry.id, greaterThan(0));
      expect(entry.taskId, 1);
      expect(entry.syncId, 'entry-1');
      expect(entry.userId, 'user-1');
      expect(entry.startedAt, startedAt);
      expect(entry.endedAt, endedAt);
      expect(entry.durationSeconds, 120);
      expect(entry.deletedAt, isNull);
    });

    test(
      'getEntriesForUser returns only active entries for the user',
      () async {
        final baseTime = DateTime(2026, 1, 1, 10, 0, 0);

        await repository.createTimeEntry(
          taskId: 1,
          syncId: 'entry-1',
          userId: 'user-1',
          startedAt: baseTime,
          endedAt: baseTime.add(const Duration(minutes: 2)),
          durationSeconds: 120,
        );

        await repository.createTimeEntry(
          taskId: 2,
          syncId: 'entry-2',
          userId: 'user-1',
          startedAt: baseTime.add(const Duration(hours: 1)),
          endedAt: baseTime.add(const Duration(hours: 1, minutes: 3)),
          durationSeconds: 180,
        );

        await repository.createTimeEntry(
          taskId: 3,
          syncId: 'entry-3',
          userId: 'user-2',
          startedAt: baseTime.add(const Duration(hours: 2)),
          endedAt: baseTime.add(const Duration(hours: 2, minutes: 5)),
          durationSeconds: 300,
        );

        final entries = await repository.getEntriesForUser('user-1');

        expect(entries, hasLength(2));
        expect(entries.every((entry) => entry.userId == 'user-1'), isTrue);
      },
    );

    test('getEntriesForUser excludes deleted entries', () async {
      final now = DateTime(2026, 1, 1, 10, 0, 0);

      await repository.createTimeEntry(
        taskId: 1,
        syncId: 'entry-active',
        userId: 'user-1',
        startedAt: now,
        endedAt: now.add(const Duration(minutes: 2)),
        durationSeconds: 120,
      );

      await repository.createTimeEntry(
        taskId: 2,
        syncId: 'entry-deleted',
        userId: 'user-1',
        startedAt: now.add(const Duration(hours: 1)),
        endedAt: now.add(const Duration(hours: 1, minutes: 2)),
        durationSeconds: 120,
      );

      final deletedEntry = await repository.getTimeEntryBySyncId(
        'entry-deleted',
      );

      expect(deletedEntry, isNotNull);

      await repository.updateFromRemote(
        id: deletedEntry!.id,
        taskId: deletedEntry.taskId,
        startedAt: deletedEntry.startedAt,
        source: deletedEntry.source,
        endedAt: deletedEntry.endedAt,
        durationSeconds: deletedEntry.durationSeconds,
        createdAt: deletedEntry.createdAt,
        updatedAt: DateTime.now(),
        deletedAt: DateTime.now(),
      );

      final entries = await repository.getEntriesForUser('user-1');

      expect(entries, hasLength(1));
      expect(entries.first.syncId, 'entry-active');
    });

    test('getEntriesForTask returns entries for the requested task', () async {
      final baseTime = DateTime(2026, 1, 1, 10, 0, 0);

      await repository.createTimeEntry(
        taskId: 1,
        syncId: 'entry-1',
        userId: 'user-1',
        startedAt: baseTime,
        endedAt: baseTime.add(const Duration(minutes: 2)),
        durationSeconds: 120,
      );

      await repository.createTimeEntry(
        taskId: 1,
        syncId: 'entry-2',
        userId: 'user-1',
        startedAt: baseTime.add(const Duration(hours: 1)),
        endedAt: baseTime.add(const Duration(hours: 1, minutes: 3)),
        durationSeconds: 180,
      );

      await repository.createTimeEntry(
        taskId: 2,
        syncId: 'entry-3',
        userId: 'user-1',
        startedAt: baseTime.add(const Duration(hours: 2)),
        endedAt: baseTime.add(const Duration(hours: 2, minutes: 5)),
        durationSeconds: 300,
      );

      final entries = await repository.getEntriesForTask(
        userId: 'user-1',
        taskId: 1,
      );

      expect(entries, hasLength(2));
      expect(entries.every((entry) => entry.taskId == 1), isTrue);
    });

    test('getTotalDurationForTask sums durations', () async {
      final baseTime = DateTime(2026, 1, 1, 10, 0, 0);

      await repository.createTimeEntry(
        taskId: 1,
        syncId: 'entry-1',
        userId: 'user-1',
        startedAt: baseTime,
        endedAt: baseTime.add(const Duration(minutes: 2)),
        durationSeconds: 120,
      );

      await repository.createTimeEntry(
        taskId: 1,
        syncId: 'entry-2',
        userId: 'user-1',
        startedAt: baseTime.add(const Duration(hours: 1)),
        endedAt: baseTime.add(const Duration(hours: 1, minutes: 5)),
        durationSeconds: 300,
      );

      await repository.createTimeEntry(
        taskId: 1,
        syncId: 'entry-3',
        userId: 'user-1',
        startedAt: baseTime.add(const Duration(hours: 2)),
        endedAt: baseTime.add(const Duration(hours: 2, minutes: 1)),
        durationSeconds: 60,
      );

      final total = await repository.getTotalDurationForTask(
        userId: 'user-1',
        taskId: 1,
      );

      expect(total, 480);
    });

    test('getTotalDurationForTask ignores entries from other tasks', () async {
      final baseTime = DateTime(2026, 1, 1, 10, 0, 0);

      await repository.createTimeEntry(
        taskId: 1,
        syncId: 'entry-1',
        userId: 'user-1',
        startedAt: baseTime,
        endedAt: baseTime.add(const Duration(minutes: 2)),
        durationSeconds: 120,
      );

      await repository.createTimeEntry(
        taskId: 2,
        syncId: 'entry-2',
        userId: 'user-1',
        startedAt: baseTime.add(const Duration(hours: 1)),
        endedAt: baseTime.add(const Duration(hours: 1, minutes: 10)),
        durationSeconds: 600,
      );

      final total = await repository.getTotalDurationForTask(
        userId: 'user-1',
        taskId: 1,
      );

      expect(total, 120);
    });

    test('getEntriesBetween filters by date range', () async {
      final day1 = DateTime(2026, 1, 1, 10, 0, 0);
      final day2 = DateTime(2026, 1, 2, 10, 0, 0);
      final day3 = DateTime(2026, 1, 3, 10, 0, 0);

      await repository.createTimeEntry(
        taskId: 1,
        syncId: 'entry-day-1',
        userId: 'user-1',
        startedAt: day1,
        endedAt: day1.add(const Duration(minutes: 5)),
        durationSeconds: 300,
      );

      await repository.createTimeEntry(
        taskId: 1,
        syncId: 'entry-day-2',
        userId: 'user-1',
        startedAt: day2,
        endedAt: day2.add(const Duration(minutes: 10)),
        durationSeconds: 600,
      );

      await repository.createTimeEntry(
        taskId: 1,
        syncId: 'entry-day-3',
        userId: 'user-1',
        startedAt: day3,
        endedAt: day3.add(const Duration(minutes: 15)),
        durationSeconds: 900,
      );

      final entries = await repository.getEntriesBetween(
        userId: 'user-1',
        start: day2,
        end: day3,
      );

      expect(entries, hasLength(1));
      expect(entries.first.syncId, 'entry-day-2');
    });

    test('getEntriesBetween excludes entries from other users', () async {
      final start = DateTime(2026, 1, 1, 0, 0, 0);
      final end = DateTime(2026, 1, 2, 0, 0, 0);

      await repository.createTimeEntry(
        taskId: 1,
        syncId: 'entry-user-1',
        userId: 'user-1',
        startedAt: DateTime(2026, 1, 1, 10, 0, 0),
        endedAt: DateTime(2026, 1, 1, 10, 5, 0),
        durationSeconds: 300,
      );

      await repository.createTimeEntry(
        taskId: 1,
        syncId: 'entry-user-2',
        userId: 'user-2',
        startedAt: DateTime(2026, 1, 1, 11, 0, 0),
        endedAt: DateTime(2026, 1, 1, 11, 5, 0),
        durationSeconds: 300,
      );

      final entries = await repository.getEntriesBetween(
        userId: 'user-1',
        start: start,
        end: end,
      );

      expect(entries, hasLength(1));
      expect(entries.first.userId, 'user-1');
    });

    test(
      'getSummaryBetween returns total duration and session count',
      () async {
        final start = DateTime(2026, 1, 1, 0, 0, 0);
        final end = DateTime(2026, 1, 2, 0, 0, 0);

        await repository.createTimeEntry(
          taskId: 1,
          syncId: 'entry-1',
          userId: 'user-1',
          startedAt: DateTime(2026, 1, 1, 10, 0, 0),
          endedAt: DateTime(2026, 1, 1, 10, 5, 0),
          durationSeconds: 300,
        );

        await repository.createTimeEntry(
          taskId: 2,
          syncId: 'entry-2',
          userId: 'user-1',
          startedAt: DateTime(2026, 1, 1, 11, 0, 0),
          endedAt: DateTime(2026, 1, 1, 11, 10, 0),
          durationSeconds: 600,
        );

        final summary = await repository.getSummaryBetween(
          userId: 'user-1',
          start: start,
          end: end,
        );

        expect(summary.totalSeconds, 900);
        expect(summary.sessionCount, 2);
      },
    );

    test('getSummariesForTasks groups entries by task', () async {
      final start = DateTime(2026, 1, 1, 0, 0, 0);
      final end = DateTime(2026, 1, 2, 0, 0, 0);

      await repository.createTimeEntry(
        taskId: 1,
        syncId: 'entry-1',
        userId: 'user-1',
        startedAt: DateTime(2026, 1, 1, 10, 0, 0),
        endedAt: DateTime(2026, 1, 1, 10, 5, 0),
        durationSeconds: 300,
      );

      await repository.createTimeEntry(
        taskId: 1,
        syncId: 'entry-2',
        userId: 'user-1',
        startedAt: DateTime(2026, 1, 1, 11, 0, 0),
        endedAt: DateTime(2026, 1, 1, 11, 10, 0),
        durationSeconds: 600,
      );

      await repository.createTimeEntry(
        taskId: 2,
        syncId: 'entry-3',
        userId: 'user-1',
        startedAt: DateTime(2026, 1, 1, 12, 0, 0),
        endedAt: DateTime(2026, 1, 1, 12, 2, 0),
        durationSeconds: 120,
      );

      final summaries = await repository.getSummariesForTasks(
        userId: 'user-1',
        start: start,
        end: end,
      );

      expect(summaries, hasLength(2));

      expect(summaries[1], isNotNull);
      expect(summaries[1]!.totalSeconds, 900);
      expect(summaries[1]!.sessionCount, 2);

      expect(summaries[2], isNotNull);
      expect(summaries[2]!.totalSeconds, 120);
      expect(summaries[2]!.sessionCount, 1);
    });

    test('getPendingSyncEntries returns unsynced entries', () async {
      final now = DateTime(2026, 1, 1, 10, 0, 0);

      final entry = await repository.createTimeEntry(
        taskId: 1,
        syncId: 'entry-1',
        userId: 'user-1',
        startedAt: now,
        endedAt: now.add(const Duration(minutes: 5)),
        durationSeconds: 300,
      );

      final pending = await repository.getPendingSyncEntries('user-1');

      expect(pending, hasLength(1));
      expect(pending.first.id, entry.id);
    });

    test('markTimeEntryAsSynced removes entry from pending sync', () async {
      final now = DateTime(2026, 1, 1, 10, 0, 0);

      final entry = await repository.createTimeEntry(
        taskId: 1,
        syncId: 'entry-1',
        userId: 'user-1',
        startedAt: now,
        endedAt: now.add(const Duration(minutes: 5)),
        durationSeconds: 300,
      );

      await repository.markTimeEntryAsSynced(entry.id);

      final pending = await repository.getPendingSyncEntries('user-1');

      expect(pending, isEmpty);
    });

    test('getTimeEntryBySyncId returns the matching entry', () async {
      final now = DateTime(2026, 1, 1, 10, 0, 0);

      await repository.createTimeEntry(
        taskId: 1,
        syncId: 'entry-unique',
        userId: 'user-1',
        startedAt: now,
        endedAt: now.add(const Duration(minutes: 5)),
        durationSeconds: 300,
      );

      final entry = await repository.getTimeEntryBySyncId('entry-unique');

      expect(entry, isNotNull);
      expect(entry!.syncId, 'entry-unique');
      expect(entry.taskId, 1);
      expect(entry.userId, 'user-1');
    });

    test('getTimeEntryBySyncId returns null for unknown sync id', () async {
      final entry = await repository.getTimeEntryBySyncId('does-not-exist');

      expect(entry, isNull);
    });

    test('createTimeEntry defaults source to tracked', () async {
      final now = DateTime(2026, 12, 19, 10);

      final entry = await repository.createTimeEntry(
        taskId: 1,
        syncId: 'test-tracked-entry',
        userId: 'user-1',
        startedAt: now,
        endedAt: now.add(const Duration(hours: 1)),
        durationSeconds: 3600,
      );

      expect(entry.source, 'tracked');
    });

    test('stores an explicitly specified manual source', () async {
      final now = DateTime(2026, 12, 19, 10);

      final id = await database
          .into(database.timeEntries)
          .insert(
            TimeEntriesCompanion.insert(
              syncId: 'test-manual-entry',
              userId: 'user-1',
              taskId: 1,
              startedAt: now,
              endedAt: Value(now.add(const Duration(hours: 2))),
              durationSeconds: const Value(7200),
              createdAt: now,
              updatedAt: now,
              syncStatus: SyncStatus.pendingCreate.name,
              source: const Value('manual'),
            ),
          );

      final entry = await (database.select(
        database.timeEntries,
      )..where((e) => e.id.equals(id))).getSingle();

      expect(entry.source, 'manual');
      expect(entry.durationSeconds, 7200);
    });
    test('createManualTimeEntry stores a manual entry', () async {
      final startedAt = DateTime(2026, 12, 19, 9);
      final endedAt = DateTime(2026, 12, 19, 11, 30);

      final entry = await repository.createManualTimeEntry(
        taskId: 1,
        syncId: 'manual-entry-1',
        userId: 'user-1',
        startedAt: startedAt,
        endedAt: endedAt,
      );

      expect(entry.source, 'manual');
      expect(entry.startedAt, startedAt);
      expect(entry.endedAt, endedAt);
      expect(entry.durationSeconds, 9000);
      expect(entry.syncStatus, SyncStatus.pendingCreate.name);
      expect(entry.deletedAt, isNull);
    });

    test('createManualTimeEntry rejects an invalid time range', () async {
      final startedAt = DateTime(2026, 12, 19, 11);
      final endedAt = DateTime(2026, 12, 19, 10);

      expect(
        () => repository.createManualTimeEntry(
          taskId: 1,
          syncId: 'invalid-manual-entry',
          userId: 'user-1',
          startedAt: startedAt,
          endedAt: endedAt,
        ),
        throwsArgumentError,
      );
    });

    test('createManualTimeEntry does not create time segments', () async {
      final startedAt = DateTime(2026, 12, 19, 9);
      final endedAt = DateTime(2026, 12, 19, 10);

      await repository.createManualTimeEntry(
        taskId: 1,
        syncId: 'manual-entry-no-segments',
        userId: 'user-1',
        startedAt: startedAt,
        endedAt: endedAt,
      );

      final segments = await database.select(database.timeEntrySegments).get();

      expect(segments, isEmpty);
    });
    test('updates manual entry timestamps and recalculates duration', () async {
      final startedAt = DateTime(2026, 12, 19, 9);
      final endedAt = DateTime(2026, 12, 19, 10);

      final entry = await repository.createManualTimeEntry(
        taskId: 1,
        syncId: 'manual-update-1',
        userId: 'user-1',
        startedAt: startedAt,
        endedAt: endedAt,
      );

      final newStartedAt = DateTime(2026, 12, 19, 8, 30);
      final newEndedAt = DateTime(2026, 12, 19, 11);

      final updated = await repository.updateManualTimeEntry(
        entryId: entry.id,
        userId: 'user-1',
        startedAt: newStartedAt,
        endedAt: newEndedAt,
      );

      final result = await repository.getTimeEntryBySyncId('manual-update-1');

      expect(updated, isTrue);
      expect(result!.startedAt, newStartedAt);
      expect(result.endedAt, newEndedAt);
      expect(result.durationSeconds, 9000);
      expect(result.syncStatus, SyncStatus.pendingUpdate.name);
    });

    test('does not allow editing a tracked session', () async {
      final now = DateTime(2026, 12, 19, 9);

      final entry = await repository.createTimeEntry(
        taskId: 1,
        syncId: 'tracked-protected-1',
        userId: 'user-1',
        startedAt: now,
        endedAt: now.add(const Duration(hours: 1)),
        durationSeconds: 3600,
      );

      final updated = await repository.updateManualTimeEntry(
        entryId: entry.id,
        userId: 'user-1',
        startedAt: now,
        endedAt: now.add(const Duration(hours: 2)),
      );

      expect(updated, isFalse);

      final unchanged = await repository.getTimeEntryBySyncId(
        'tracked-protected-1',
      );

      expect(unchanged!.durationSeconds, 3600);
    });

    test('does not allow editing another user manual entry', () async {
      final now = DateTime(2026, 12, 19, 9);

      final entry = await repository.createManualTimeEntry(
        taskId: 1,
        syncId: 'manual-protected-1',
        userId: 'user-1',
        startedAt: now,
        endedAt: now.add(const Duration(hours: 1)),
      );

      final updated = await repository.updateManualTimeEntry(
        entryId: entry.id,
        userId: 'user-2',
        startedAt: now,
        endedAt: now.add(const Duration(hours: 2)),
      );

      expect(updated, isFalse);
    });

    test('does not allow editing a deleted manual entry', () async {
      final now = DateTime(2026, 12, 19, 9);

      final entry = await repository.createManualTimeEntry(
        taskId: 1,
        syncId: 'manual-deleted-1',
        userId: 'user-1',
        startedAt: now,
        endedAt: now.add(const Duration(hours: 1)),
      );

      await repository.softDeleteTimeEntry(entryId: entry.id, userId: 'user-1');

      final updated = await repository.updateManualTimeEntry(
        entryId: entry.id,
        userId: 'user-1',
        startedAt: now,
        endedAt: now.add(const Duration(hours: 2)),
      );

      expect(updated, isFalse);
    });

    test('rejects invalid manual entry update time range', () async {
      final now = DateTime(2026, 12, 19, 9);

      final entry = await repository.createManualTimeEntry(
        taskId: 1,
        syncId: 'manual-invalid-update-1',
        userId: 'user-1',
        startedAt: now,
        endedAt: now.add(const Duration(hours: 1)),
      );

      expect(
        () => repository.updateManualTimeEntry(
          entryId: entry.id,
          userId: 'user-1',
          startedAt: now,
          endedAt: now,
        ),
        throwsArgumentError,
      );
    });
  });
  test('history keeps time entries when their task is deleted', () async {
    final taskId = await database
        .into(database.tasks)
        .insert(
          TasksCompanion.insert(
            syncId: 'task-sync-1',
            userId: 'user-1',
            name: 'Deleted Task',
            description: const Value(null),
            createdAt: DateTime(2026, 1, 1),
            updatedAt: DateTime(2026, 1, 1),
            syncStatus: SyncStatus.synced.name,
          ),
        );

    await repository.createTimeEntry(
      taskId: taskId,
      syncId: 'entry-sync-1',
      userId: 'user-1',
      startedAt: DateTime(2026, 1, 1, 10),
      endedAt: DateTime(2026, 1, 1, 11),
      durationSeconds: 3600,
    );

    await (database.update(
      database.tasks,
    )..where((task) => task.id.equals(taskId))).write(
      TasksCompanion(
        deletedAt: Value(DateTime(2026, 1, 2)),
        updatedAt: Value(DateTime(2026, 1, 2)),
        syncStatus: Value(SyncStatus.pendingDelete.name),
      ),
    );

    final history = await repository.getHistoryForUser('user-1');

    expect(history, hasLength(1));
    expect(history.first.taskId, taskId);
    expect(history.first.taskName, 'Deleted Task');
    expect(history.first.durationSeconds, 3600);
  });

  test(
    'completeTimeEntry attaches all paused segments to the same session',
    () async {
      final startedAt = DateTime(2026, 1, 1, 10);
      final sessionSyncId = 'session-multiple-segments';

      await repository.createTimeEntrySegment(
        userId: 'user-1',
        taskId: 1,
        syncId: 'test-segment-1',
        sessionSyncId: sessionSyncId,
        startedAt: startedAt,
        endedAt: startedAt.add(const Duration(minutes: 10)),
        durationSeconds: 600,
      );

      await repository.createTimeEntrySegment(
        userId: 'user-1',
        taskId: 1,
        syncId: 'test-segment-1',
        sessionSyncId: sessionSyncId,
        startedAt: startedAt.add(const Duration(minutes: 20)),
        endedAt: startedAt.add(const Duration(minutes: 35)),
        durationSeconds: 900,
      );

      final entry = await repository.completeTimeEntry(
        taskId: 1,
        syncId: sessionSyncId,
        userId: 'user-1',
        startedAt: startedAt,
        endedAt: startedAt.add(const Duration(minutes: 35)),
        durationSeconds: 1500,
      );

      final segments = await (database.select(
        database.timeEntrySegments,
      )..where((segment) => segment.sessionSyncId.equals(sessionSyncId))).get();

      expect(segments, hasLength(2));
      expect(
        segments.every((segment) => segment.timeEntryId == entry.id),
        isTrue,
      );
    },
  );

  test(
    'completeTimeEntry links the final running segment to its parent',
    () async {
      final startedAt = DateTime(2026, 1, 1, 10);
      final endedAt = startedAt.add(const Duration(minutes: 30));

      final entry = await repository.completeTimeEntry(
        taskId: 1,
        syncId: 'session-final-segment',
        userId: 'user-1',
        startedAt: startedAt,
        endedAt: endedAt,
        durationSeconds: 1800,
        segmentStartedAt: startedAt,
        segmentDurationSeconds: 1800,
      );

      final segments =
          await (database.select(database.timeEntrySegments)..where(
                (segment) =>
                    segment.sessionSyncId.equals('session-final-segment'),
              ))
              .get();

      expect(segments, hasLength(1));
      expect(segments.first.timeEntryId, entry.id);
      expect(segments.first.durationSeconds, 1800);
    },
  );

  test(
    'completeTimeEntry does not attach segments from another session',
    () async {
      final startedAt = DateTime(2026, 1, 1, 10);

      await repository.createTimeEntrySegment(
        userId: 'user-1',
        taskId: 1,
        sessionSyncId: 'session-other',
        syncId: 'test-segment-1',
        startedAt: startedAt,
        endedAt: startedAt.add(const Duration(minutes: 5)),
        durationSeconds: 300,
      );

      await repository.createTimeEntrySegment(
        userId: 'user-1',
        taskId: 1,
        sessionSyncId: 'session-current',
        syncId: 'test-segment-2',
        startedAt: startedAt.add(const Duration(minutes: 10)),
        endedAt: startedAt.add(const Duration(minutes: 20)),
        durationSeconds: 600,
      );

      final entry = await repository.completeTimeEntry(
        taskId: 1,
        syncId: 'session-current',
        userId: 'user-1',
        startedAt: startedAt,
        endedAt: startedAt.add(const Duration(minutes: 20)),
        durationSeconds: 600,
      );

      final otherSegments =
          await (database.select(database.timeEntrySegments)..where(
                (segment) => segment.sessionSyncId.equals('session-other'),
              ))
              .get();

      final currentSegments =
          await (database.select(database.timeEntrySegments)..where(
                (segment) => segment.sessionSyncId.equals('session-current'),
              ))
              .get();

      expect(otherSegments, hasLength(1));
      expect(otherSegments.first.timeEntryId, isNull);

      expect(currentSegments, hasLength(1));
      expect(currentSegments.first.timeEntryId, entry.id);
    },
  );

  test(
    'completeTimeEntry preserves legacy segments without session identifiers',
    () async {
      final startedAt = DateTime(2026, 1, 1, 10);

      // Simulate a segment created before session linking was introduced.
      await database
          .into(database.timeEntrySegments)
          .insert(
            TimeEntrySegmentsCompanion.insert(
              userId: 'user-1',
              taskId: 1,
              startedAt: startedAt,
              endedAt: startedAt.add(const Duration(minutes: 5)),
              durationSeconds: 300,
            ),
          );

      final entry = await repository.completeTimeEntry(
        taskId: 1,
        syncId: 'session-new',
        userId: 'user-1',
        startedAt: startedAt,
        endedAt: startedAt.add(const Duration(minutes: 15)),
        durationSeconds: 900,
      );

      final allSegments = await database
          .select(database.timeEntrySegments)
          .get();

      expect(allSegments, hasLength(1));
      expect(allSegments.first.sessionSyncId, isNull);
      expect(allSegments.first.timeEntryId, isNull);
      expect(allSegments.first.durationSeconds, 300);

      final createdEntry = await repository.getTimeEntryBySyncId('session-new');

      expect(createdEntry, isNotNull);
      expect(createdEntry!.id, entry.id);
    },
  );

  group('getTimeEntryWithSegments', () {
    test(
      'returns a session with its segments in chronological order',
      () async {
        final startedAt = DateTime(2026, 1, 1, 10);
        final entry = await repository.completeTimeEntry(
          taskId: 1,
          syncId: 'session-details',
          userId: 'user-1',
          startedAt: startedAt,
          endedAt: startedAt.add(const Duration(minutes: 40)),
          durationSeconds: 1500,
        );

        // Insert the segments and link them to the existing session.
        for (final interval in [
          (
            start: startedAt.add(const Duration(minutes: 20)),
            end: startedAt.add(const Duration(minutes: 35)),
            duration: 900,
          ),
          (
            start: startedAt,
            end: startedAt.add(const Duration(minutes: 10)),
            duration: 600,
          ),
        ]) {
          await database
              .into(database.timeEntrySegments)
              .insert(
                TimeEntrySegmentsCompanion.insert(
                  userId: 'user-1',
                  taskId: 1,
                  sessionSyncId: const Value('session-details'),
                  timeEntryId: Value(entry.id),
                  startedAt: interval.start,
                  endedAt: interval.end,
                  durationSeconds: interval.duration,
                ),
              );
        }

        final result = await repository.getTimeEntryWithSegments(
          entryId: entry.id,
          userId: 'user-1',
        );

        expect(result, isNotNull);
        expect(result!.entry.id, entry.id);
        expect(result.segments, hasLength(2));
        expect(result.segments.first.startedAt, startedAt);
        expect(
          result.segments.last.startedAt,
          startedAt.add(const Duration(minutes: 20)),
        );
      },
    );

    test('returns null when the session belongs to another user', () async {
      final now = DateTime(2026, 1, 1, 10);

      final entry = await repository.createTimeEntry(
        taskId: 1,
        syncId: 'private-session',
        userId: 'user-1',
        startedAt: now,
        endedAt: now.add(const Duration(minutes: 10)),
        durationSeconds: 600,
      );

      final result = await repository.getTimeEntryWithSegments(
        entryId: entry.id,
        userId: 'user-2',
      );

      expect(result, isNull);
    });

    test('returns null for a deleted session', () async {
      final now = DateTime(2026, 1, 1, 10);

      final entry = await repository.createTimeEntry(
        taskId: 1,
        syncId: 'deleted-session',
        userId: 'user-1',
        startedAt: now,
        endedAt: now.add(const Duration(minutes: 10)),
        durationSeconds: 600,
      );

      await repository.updateFromRemote(
        id: entry.id,
        taskId: entry.taskId,
        startedAt: entry.startedAt,
        endedAt: entry.endedAt,
        source: entry.source,
        durationSeconds: entry.durationSeconds,
        createdAt: entry.createdAt,
        updatedAt: now.add(const Duration(minutes: 1)),
        deletedAt: now.add(const Duration(minutes: 1)),
      );

      final result = await repository.getTimeEntryWithSegments(
        entryId: entry.id,
        userId: 'user-1',
      );

      expect(result, isNull);
    });
    test('creates tracked time entries with tracked source', () async {
      final now = DateTime(2026, 1, 1, 10);
      final entry = await repository.createTimeEntry(
        taskId: 1,
        syncId: 'tracked-source-test',
        userId: "user-1",
        startedAt: now,
        endedAt: now.add(const Duration(minutes: 10)),
        durationSeconds: 600,
      );

      expect(entry.source, 'tracked');
    });
    test('completes tracked sessions with tracked source', () async {
      final now = DateTime(2026, 1, 1, 10);
      final entry = await repository.completeTimeEntry(
        taskId: 1,
        syncId: 'completed-source-test',
        userId: "user-1",
        startedAt: now,
        endedAt: now.add(const Duration(minutes: 10)),
        durationSeconds: 600,
      );

      expect(entry.source, 'tracked');
    });
  });
  group('softDeleteTimeEntry', () {
    var userId = 'user-1';
    var taskId = 1;
    test('soft-deletes an existing session', () async {
      final entry = await repository.createTimeEntry(
        taskId: taskId,
        syncId: 'delete-test-session',
        userId: userId,
        startedAt: DateTime(2026, 12, 18, 10),
        endedAt: DateTime(2026, 12, 18, 11),
        durationSeconds: 3600,
      );

      final result = await repository.softDeleteTimeEntry(
        entryId: entry.id,
        userId: userId,
      );

      expect(result, isTrue);

      final deletedEntry = await repository.getTimeEntryBySyncId(
        'delete-test-session',
      );

      expect(deletedEntry, isNotNull);
      expect(deletedEntry!.deletedAt, isNotNull);
      expect(deletedEntry.syncStatus, SyncStatus.pendingDelete.name);

      // Deleted sessions must not appear in normal history queries.
      final entries = await repository.getEntriesForUser(userId);
      expect(entries.any((e) => e.id == entry.id), isFalse);
    });

    test('does not delete another user\'s session', () async {
      final entry = await repository.createTimeEntry(
        taskId: taskId,
        syncId: 'other-user-delete-test',
        userId: userId,
        startedAt: DateTime(2026, 12, 18, 10),
        endedAt: DateTime(2026, 12, 18, 11),
        durationSeconds: 3600,
      );

      final result = await repository.softDeleteTimeEntry(
        entryId: entry.id,
        userId: 'another-user',
      );

      expect(result, isFalse);

      final unchangedEntry = await repository.getTimeEntryBySyncId(
        'other-user-delete-test',
      );

      expect(unchangedEntry!.deletedAt, isNull);
    });

    test('does not delete an already deleted session again', () async {
      final entry = await repository.createTimeEntry(
        taskId: taskId,
        syncId: 'repeated-delete-test',
        userId: userId,
        startedAt: DateTime(2026, 12, 18, 10),
        endedAt: DateTime(2026, 12, 18, 11),
        durationSeconds: 3600,
      );

      final firstResult = await repository.softDeleteTimeEntry(
        entryId: entry.id,
        userId: userId,
      );

      final secondResult = await repository.softDeleteTimeEntry(
        entryId: entry.id,
        userId: userId,
      );

      expect(firstResult, isTrue);
      expect(secondResult, isFalse);
    });
  });
  group('deleteSegmentsForSession', () {
    test('deletes all segments belonging to the discarded session', () async {
      const userId = 'user-1';
      const discardedSessionId = 'session-discarded';
      const otherSessionId = 'session-other';

      await repository.createTimeEntrySegment(
        syncId: 'segment-1',
        userId: userId,
        taskId: 1,
        sessionSyncId: discardedSessionId,
        startedAt: DateTime(2026, 12, 30, 9),
        endedAt: DateTime(2026, 12, 30, 9, 30),
        durationSeconds: 1800,
      );

      await repository.createTimeEntrySegment(
        syncId: 'segment-2',
        userId: userId,
        taskId: 1,
        sessionSyncId: discardedSessionId,
        startedAt: DateTime(2026, 12, 30, 10),
        endedAt: DateTime(2026, 12, 30, 10, 15),
        durationSeconds: 900,
      );

      await repository.createTimeEntrySegment(
        syncId: 'segment-3',
        userId: userId,
        taskId: 1,
        sessionSyncId: otherSessionId,
        startedAt: DateTime(2026, 12, 30, 11),
        endedAt: DateTime(2026, 12, 30, 11, 30),
        durationSeconds: 1800,
      );

      await repository.deleteSegmentsForSession(
        userId: userId,
        sessionSyncId: discardedSessionId,
      );

      final remaining = await (database.select(
        database.timeEntrySegments,
      )).get();

      expect(remaining, hasLength(1));
      expect(remaining.single.syncId, 'segment-3');
      expect(remaining.single.sessionSyncId, otherSessionId);
    });

    test('does not delete segments belonging to another user', () async {
      await repository.createTimeEntrySegment(
        syncId: 'segment-user-2',
        userId: 'user-2',
        taskId: 1,
        sessionSyncId: 'same-session-id',
        startedAt: DateTime(2026, 12, 30, 9),
        endedAt: DateTime(2026, 12, 30, 9, 30),
        durationSeconds: 1800,
      );

      await repository.deleteSegmentsForSession(
        userId: 'user-1',
        sessionSyncId: 'same-session-id',
      );

      final remaining = await (database.select(
        database.timeEntrySegments,
      )).get();

      expect(remaining, hasLength(1));
      expect(remaining.single.userId, 'user-2');
    });
  });
}
