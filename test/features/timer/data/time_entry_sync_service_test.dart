import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drift/native.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:time_tracker/core/services/database/app_database.dart';
import 'package:time_tracker/core/sync/sync_status.dart';
import 'package:time_tracker/features/tasks/data/task_repository.dart';
import 'package:time_tracker/features/timer/data/time_entry_repository.dart';
import 'package:time_tracker/features/timer/data/time_entry_sync_service.dart';

import 'package:time_tracker/features/tasks/data/task_sync_service.dart';
import 'package:drift/drift.dart' as drift;

void main() {
  late AppDatabase database;
  late TaskRepository taskRepository;
  late TimeEntryRepository timeEntryRepository;
  late FakeFirebaseFirestore firestore;
  late TimeEntrySyncService syncService;

  const userId = 'user-1';

  late int taskId;

  final startedAt = DateTime(2026, 12, 20, 10);
  final endedAt = DateTime(2026, 12, 20, 11);

  CollectionReference<Map<String, dynamic>> remoteEntries() {
    return firestore.collection('users').doc(userId).collection('timeEntries');
  }

  setUp(() async {
    database = AppDatabase.forTesting(NativeDatabase.memory());

    taskRepository = TaskRepository(database);
    timeEntryRepository = TimeEntryRepository(database);
    firestore = FakeFirebaseFirestore();

    syncService = TimeEntrySyncService(
      timeEntryRepository: timeEntryRepository,
      taskRepository: taskRepository,
      firestore: firestore,
    );

    taskId = await taskRepository.createTask(
      name: 'Test task',
      syncId: 'task-sync-1',
      userId: userId,
    );

    await taskRepository.markTaskAsSynced(taskId);
  });

  tearDown(() async {
    await database.close();
  });

  group('TimeEntrySyncService', () {
    test('uploads tracked entries with source tracked', () async {
      await timeEntryRepository.createTimeEntry(
        taskId: taskId,
        syncId: 'tracked-1',
        userId: userId,
        startedAt: startedAt,
        endedAt: endedAt,
        durationSeconds: 3600,
      );

      await syncService.syncTimeEntries(userId);

      final remote = await remoteEntries().doc('tracked-1').get();
      final local = await timeEntryRepository.getTimeEntryBySyncId('tracked-1');

      expect(remote.exists, isTrue);
      expect(remote.data()?['source'], 'tracked');
      expect(remote.data()?['taskSyncId'], 'task-sync-1');

      expect(local, isNotNull);
      expect(local!.syncStatus, SyncStatus.synced.name);
    });

    test('uploads manual entries with source manual', () async {
      await timeEntryRepository.createManualTimeEntry(
        taskId: taskId,
        syncId: 'manual-1',
        userId: userId,
        startedAt: startedAt,
        endedAt: endedAt,
      );

      await syncService.syncTimeEntries(userId);

      final remote = await remoteEntries().doc('manual-1').get();
      final local = await timeEntryRepository.getTimeEntryBySyncId('manual-1');

      expect(remote.exists, isTrue);
      expect(remote.data()?['source'], 'manual');
      expect(remote.data()?['durationSeconds'], 3600);

      expect(local, isNotNull);
      expect(local!.source, 'manual');
      expect(local.syncStatus, SyncStatus.synced.name);
    });

    test('downloads a remote manual entry with its source', () async {
      final remoteStartedAt = DateTime(2026, 12, 19, 10);
      final remoteEndedAt = DateTime(2026, 12, 19, 11);

      await remoteEntries().doc('remote-manual-1').set({
        'syncId': 'remote-manual-1',
        'userId': userId,
        'taskSyncId': 'task-sync-1',
        'source': 'manual',
        'startedAt': Timestamp.fromDate(remoteStartedAt),
        'endedAt': Timestamp.fromDate(remoteEndedAt),
        'durationSeconds': 3600,
        'createdAt': Timestamp.fromDate(remoteStartedAt),
        'updatedAt': Timestamp.fromDate(remoteStartedAt),
        'deletedAt': null,
      });

      await syncService.syncTimeEntries(userId);

      final local = await timeEntryRepository.getTimeEntryBySyncId(
        'remote-manual-1',
      );

      expect(local, isNotNull);
      expect(local!.source, 'manual');
      expect(local.durationSeconds, 3600);
      expect(local.syncStatus, SyncStatus.synced.name);
    });

    test('uploads manual entry updates', () async {
      await timeEntryRepository.createManualTimeEntry(
        taskId: taskId,
        syncId: 'manual-update-1',
        userId: userId,
        startedAt: startedAt,
        endedAt: endedAt,
      );

      await syncService.syncTimeEntries(userId);

      final updatedStartedAt = DateTime(2026, 12, 20, 12);
      final updatedEndedAt = DateTime(2026, 12, 20, 13, 30);

      final updated = await timeEntryRepository.updateManualTimeEntry(
        entryId: (await timeEntryRepository.getTimeEntryBySyncId(
          'manual-update-1',
        ))!.id,
        userId: userId,
        startedAt: updatedStartedAt,
        endedAt: updatedEndedAt,
      );

      expect(updated, isTrue);

      await syncService.syncTimeEntries(userId);

      final remote = await remoteEntries().doc('manual-update-1').get();
      final data = remote.data()!;

      expect(data['source'], 'manual');
      expect((data['startedAt'] as Timestamp).toDate(), updatedStartedAt);
      expect((data['endedAt'] as Timestamp).toDate(), updatedEndedAt);
      expect(data['durationSeconds'], 5400);

      final local = await timeEntryRepository.getTimeEntryBySyncId(
        'manual-update-1',
      );

      expect(local!.syncStatus, SyncStatus.synced.name);
    });

    test('uploads deletion as a remote tombstone', () async {
      await timeEntryRepository.createManualTimeEntry(
        taskId: taskId,
        syncId: 'manual-delete-1',
        userId: userId,
        startedAt: startedAt,
        endedAt: endedAt,
      );

      await syncService.syncTimeEntries(userId);

      final entry = await timeEntryRepository.getTimeEntryBySyncId(
        'manual-delete-1',
      );

      expect(entry, isNotNull);

      final deleted = await timeEntryRepository.softDeleteTimeEntry(
        entryId: entry!.id,
        userId: userId,
      );

      expect(deleted, isTrue);

      await syncService.syncTimeEntries(userId);

      final remote = await remoteEntries().doc('manual-delete-1').get();
      final data = remote.data()!;

      expect(remote.exists, isTrue);
      expect(data['source'], 'manual');
      expect(data['deletedAt'], isA<Timestamp>());

      final local = await timeEntryRepository.getTimeEntryBySyncId(
        'manual-delete-1',
      );

      expect(local!.deletedAt, isNotNull);
      expect(local.syncStatus, SyncStatus.synced.name);
    });

    test('downloads a remote deletion', () async {
      await timeEntryRepository.createManualTimeEntry(
        taskId: taskId,
        syncId: 'remote-delete-1',
        userId: userId,
        startedAt: startedAt,
        endedAt: endedAt,
      );

      await syncService.syncTimeEntries(userId);

      final deletionTime = DateTime.now().add(const Duration(days: 1));

      await remoteEntries().doc('remote-delete-1').update({
        'deletedAt': Timestamp.fromDate(deletionTime),
        'updatedAt': Timestamp.fromDate(deletionTime),
      });

      await syncService.syncTimeEntries(userId);

      final local = await timeEntryRepository.getTimeEntryBySyncId(
        'remote-delete-1',
      );

      expect(local, isNotNull);
      expect(local!.deletedAt, isNotNull);
      expect(local.syncStatus, SyncStatus.synced.name);
    });
    test(
      'syncs historical tracked and manual entries after their task is deleted',
      () async {
        // Create a tracked session.
        await timeEntryRepository.createTimeEntry(
          taskId: taskId,
          syncId: 'deleted-task-tracked-1',
          userId: userId,
          startedAt: startedAt,
          endedAt: endedAt,
          durationSeconds: 3600,
        );

        // Create a manual session.
        await timeEntryRepository.createManualTimeEntry(
          taskId: taskId,
          syncId: 'deleted-task-manual-1',
          userId: userId,
          startedAt: startedAt,
          endedAt: endedAt,
        );

        // Delete the task locally.
        await taskRepository.deleteTask(taskId);

        // Synchronize tasks first, matching SyncController's actual order.
        final taskSyncService = TaskSyncService(
          taskRepository: taskRepository,
          firestore: firestore,
        );

        await taskSyncService.syncTasks(userId);

        // Then synchronize the historical sessions.
        await syncService.syncTimeEntries(userId);

        // Verify the remote task is retained as a tombstone.
        final remoteTask = await firestore
            .collection('users')
            .doc(userId)
            .collection('tasks')
            .doc('task-sync-1')
            .get();

        expect(remoteTask.exists, isTrue);
        expect(remoteTask.data()?['deletedAt'], isA<Timestamp>());

        // Verify both historical sessions were uploaded.
        final remoteTracked = await remoteEntries()
            .doc('deleted-task-tracked-1')
            .get();

        final remoteManual = await remoteEntries()
            .doc('deleted-task-manual-1')
            .get();

        expect(remoteTracked.exists, isTrue);
        expect(remoteTracked.data()?['source'], 'tracked');
        expect(remoteTracked.data()?['taskSyncId'], 'task-sync-1');
        expect(remoteTracked.data()?['deletedAt'], isNull);

        expect(remoteManual.exists, isTrue);
        expect(remoteManual.data()?['source'], 'manual');
        expect(remoteManual.data()?['taskSyncId'], 'task-sync-1');
        expect(remoteManual.data()?['deletedAt'], isNull);

        // Verify local historical records still exist and are synchronized.
        final localTracked = await timeEntryRepository.getTimeEntryBySyncId(
          'deleted-task-tracked-1',
        );

        final localManual = await timeEntryRepository.getTimeEntryBySyncId(
          'deleted-task-manual-1',
        );

        expect(localTracked, isNotNull);
        expect(localTracked!.deletedAt, isNull);
        expect(localTracked.syncStatus, SyncStatus.synced.name);

        expect(localManual, isNotNull);
        expect(localManual!.deletedAt, isNull);
        expect(localManual.source, 'manual');
        expect(localManual.syncStatus, SyncStatus.synced.name);
      },
    );
    test(
      'uploads pending session after receiving a remote task deletion',
      () async {
        // Create a pending session on this device.
        await timeEntryRepository.createTimeEntry(
          taskId: taskId,
          syncId: 'pending-after-remote-task-delete',
          userId: userId,
          startedAt: startedAt,
          endedAt: endedAt,
          durationSeconds: 3600,
        );

        // Simulate another device deleting the task remotely.
        final deletionTime = DateTime(2026, 12, 20, 14);

        await firestore
            .collection('users')
            .doc(userId)
            .collection('tasks')
            .doc('task-sync-1')
            .set({
              'syncId': 'task-sync-1',
              'userId': userId,
              'name': 'Test task',
              'description': null,
              'createdAt': Timestamp.fromDate(startedAt),
              'updatedAt': Timestamp.fromDate(deletionTime),
              'archived': false,
              'favorite': false,
              'deletedAt': Timestamp.fromDate(deletionTime),
              'category': null,
              'color': null,
              'estimatedDurationSeconds': null,
            });

        // Receive the remote task deletion first.
        final taskSyncService = TaskSyncService(
          taskRepository: taskRepository,
          firestore: firestore,
        );

        await taskSyncService.syncTasks(userId);

        final localTask = await taskRepository.getTaskById(taskId);

        expect(localTask, isNotNull);
        expect(localTask!.deletedAt, deletionTime);

        // Now synchronize the pending session.
        await syncService.syncTimeEntries(userId);

        final remoteEntry = await remoteEntries()
            .doc('pending-after-remote-task-delete')
            .get();

        final localEntry = await timeEntryRepository.getTimeEntryBySyncId(
          'pending-after-remote-task-delete',
        );

        expect(remoteEntry.exists, isTrue);
        expect(remoteEntry.data()?['taskSyncId'], 'task-sync-1');
        expect(remoteEntry.data()?['deletedAt'], isNull);

        expect(localEntry, isNotNull);
        expect(localEntry!.deletedAt, isNull);
        expect(localEntry.syncStatus, SyncStatus.synced.name);
      },
    );

    test(
      'downloads a minimal remote tombstone without normal entry fields',
      () async {
        const syncId = 'minimal-tombstone-1';

        final entry = await timeEntryRepository.createTimeEntry(
          taskId: taskId,
          syncId: syncId,
          userId: userId,
          startedAt: startedAt,
          endedAt: endedAt,
          durationSeconds: 3600,
        );

        // The local entry must already be synchronized so the pull
        // phase can safely apply the remote deletion.
        await timeEntryRepository.markTimeEntryAsSynced(entry.id);

        final deletedAt = DateTime.now()
            .add(const Duration(minutes: 5))
            .copyWith(millisecond: 0, microsecond: 0);

        // Deliberately omit taskSyncId, startedAt, createdAt,
        // and durationSeconds.
        await remoteEntries().doc(syncId).set({
          'syncId': syncId,
          'userId': userId,
          'updatedAt': Timestamp.fromDate(deletedAt),
          'deletedAt': Timestamp.fromDate(deletedAt),
        });

        await syncService.syncTimeEntries(userId);

        final updatedEntry = await timeEntryRepository.getTimeEntryBySyncId(
          syncId,
        );

        expect(updatedEntry, isNotNull);
        expect(updatedEntry!.deletedAt, deletedAt);
        expect(updatedEntry.syncStatus, SyncStatus.synced.name);

        // Deleted entries must no longer appear in normal session queries.
        final visibleEntries = await timeEntryRepository.getEntriesForUser(
          userId,
        );

        expect(visibleEntries.any((item) => item.syncId == syncId), isFalse);
      },
    );

    test('preserves local source when remote tombstone omits source', () async {
      const syncId = 'manual-minimal-tombstone-1';

      final entry = await timeEntryRepository.createManualTimeEntry(
        taskId: taskId,
        syncId: syncId,
        userId: userId,
        startedAt: startedAt,
        endedAt: endedAt,
      );

      await timeEntryRepository.markTimeEntryAsSynced(entry.id);

      final deletedAt = DateTime.now()
          .add(const Duration(minutes: 5))
          .copyWith(millisecond: 0, microsecond: 0);

      await remoteEntries().doc(syncId).set({
        'syncId': syncId,
        'userId': userId,
        'updatedAt': Timestamp.fromDate(deletedAt),
        'deletedAt': Timestamp.fromDate(deletedAt),
      });

      await syncService.syncTimeEntries(userId);

      final updatedEntry = await timeEntryRepository.getTimeEntryBySyncId(
        syncId,
      );

      expect(updatedEntry, isNotNull);
      expect(updatedEntry!.deletedAt, deletedAt);
      expect(updatedEntry.source, 'manual');
      expect(updatedEntry.syncStatus, SyncStatus.synced.name);
    });
    test(
      'does not resurrect a locally deleted session from an older remote entry',
      () async {
        const syncId = 'locally-deleted-older-remote';

        final entry = await timeEntryRepository.createTimeEntry(
          taskId: taskId,
          syncId: syncId,
          userId: userId,
          startedAt: startedAt,
          endedAt: endedAt,
          durationSeconds: 3600,
        );

        await timeEntryRepository.softDeleteTimeEntry(
          entryId: entry.id,
          userId: userId,
        );

        final deletedEntry = await timeEntryRepository.getTimeEntryBySyncId(
          syncId,
        );

        expect(deletedEntry!.deletedAt, isNotNull);

        await timeEntryRepository.markTimeEntryAsSynced(entry.id);

        await remoteEntries().doc(syncId).set({
          'syncId': syncId,
          'userId': userId,
          'taskSyncId': 'task-sync-1',
          'source': 'tracked',
          'startedAt': Timestamp.fromDate(startedAt),
          'endedAt': Timestamp.fromDate(endedAt),
          'durationSeconds': 3600,
          'createdAt': Timestamp.fromDate(startedAt),
          'updatedAt': Timestamp.fromDate(
            deletedEntry.deletedAt!.subtract(const Duration(minutes: 1)),
          ),
        });

        await syncService.syncTimeEntries(userId);

        final result = await timeEntryRepository.getTimeEntryBySyncId(syncId);

        expect(result!.deletedAt, isNotNull);
        expect(
          (await timeEntryRepository.getEntriesForUser(
            userId,
          )).any((item) => item.syncId == syncId),
          isFalse,
        );
      },
    );

    test(
      'does not resurrect a locally deleted session from a newer remote entry',
      () async {
        const syncId = 'locally-deleted-newer-remote';

        final entry = await timeEntryRepository.createTimeEntry(
          taskId: taskId,
          syncId: syncId,
          userId: userId,
          startedAt: startedAt,
          endedAt: endedAt,
          durationSeconds: 3600,
        );

        await timeEntryRepository.softDeleteTimeEntry(
          entryId: entry.id,
          userId: userId,
        );

        final deletedEntry = await timeEntryRepository.getTimeEntryBySyncId(
          syncId,
        );

        expect(deletedEntry!.deletedAt, isNotNull);

        await timeEntryRepository.markTimeEntryAsSynced(entry.id);

        await remoteEntries().doc(syncId).set({
          'syncId': syncId,
          'userId': userId,
          'taskSyncId': 'task-sync-1',
          'source': 'tracked',
          'startedAt': Timestamp.fromDate(startedAt),
          'endedAt': Timestamp.fromDate(endedAt),
          'durationSeconds': 3600,
          'createdAt': Timestamp.fromDate(startedAt),
          'updatedAt': Timestamp.fromDate(
            deletedEntry.deletedAt!.add(const Duration(minutes: 1)),
          ),
        });

        await syncService.syncTimeEntries(userId);

        final result = await timeEntryRepository.getTimeEntryBySyncId(syncId);

        expect(result!.deletedAt, isNotNull);
        expect(
          (await timeEntryRepository.getEntriesForUser(
            userId,
          )).any((item) => item.syncId == syncId),
          isFalse,
        );
      },
    );
    test(
      'repeated synchronization does not duplicate or modify an unchanged session',
      () async {
        const syncId = 'idempotent-session-1';

        await timeEntryRepository.createManualTimeEntry(
          taskId: taskId,
          syncId: syncId,
          userId: userId,
          startedAt: startedAt,
          endedAt: endedAt,
        );

        // First synchronization.
        await syncService.syncTimeEntries(userId);

        final firstRemote = await remoteEntries().doc(syncId).get();
        expect(firstRemote.exists, isTrue);

        final firstData = firstRemote.data()!;
        final firstUpdatedAt = firstData['updatedAt'] as Timestamp;

        // Second synchronization should be a no-op.
        await syncService.syncTimeEntries(userId);

        final secondRemote = await remoteEntries().doc(syncId).get();
        final secondData = secondRemote.data()!;

        expect(secondRemote.exists, isTrue);
        expect(secondData['syncId'], syncId);
        expect(secondData['userId'], userId);
        expect(secondData['source'], 'manual');
        expect(secondData['durationSeconds'], 3600);
        expect(secondData['updatedAt'], firstUpdatedAt);

        final allRemoteEntries = await remoteEntries().get();

        expect(
          allRemoteEntries.docs.where((doc) => doc.id == syncId).length,
          1,
        );

        final local = await timeEntryRepository.getTimeEntryBySyncId(syncId);

        expect(local, isNotNull);
        expect(local!.syncStatus, SyncStatus.synced.name);
      },
    );
    test(
      'keeps unfinished entries pending and retries them on the next sync',
      () async {
        await timeEntryRepository.createManualTimeEntry(
          taskId: taskId,
          syncId: 'retry-first',
          userId: userId,
          startedAt: startedAt,
          endedAt: endedAt,
        );

        final second = await timeEntryRepository.createManualTimeEntry(
          taskId: taskId,
          syncId: 'retry-second',
          userId: userId,
          startedAt: startedAt.add(const Duration(hours: 1)),
          endedAt: endedAt.add(const Duration(hours: 1)),
        );

        // Make the second entry invalid so its upload fails.
        await (database.update(database.timeEntries)
              ..where((entry) => entry.id.equals(second.id)))
            .write(const TimeEntriesCompanion(taskId: drift.Value(-999)));

        await expectLater(
          syncService.syncTimeEntries(userId),
          throwsA(isA<StateError>()),
        );

        // The first upload succeeded before the second one failed.
        final firstRemote = await remoteEntries().doc('retry-first').get();
        expect(firstRemote.exists, isTrue);

        final firstLocal = await timeEntryRepository.getTimeEntryBySyncId(
          'retry-first',
        );
        expect(firstLocal!.syncStatus, SyncStatus.synced.name);

        // The failed entry must remain pending.
        final secondRemote = await remoteEntries().doc('retry-second').get();
        expect(secondRemote.exists, isFalse);

        final secondLocal = await timeEntryRepository.getTimeEntryBySyncId(
          'retry-second',
        );
        expect(secondLocal!.syncStatus, SyncStatus.pendingCreate.name);

        // Restore its valid task reference and retry.
        await (database.update(database.timeEntries)
              ..where((entry) => entry.id.equals(second.id)))
            .write(TimeEntriesCompanion(taskId: drift.Value(taskId)));

        await syncService.syncTimeEntries(userId);

        final retriedRemote = await remoteEntries().doc('retry-second').get();
        expect(retriedRemote.exists, isTrue);

        final retriedLocal = await timeEntryRepository.getTimeEntryBySyncId(
          'retry-second',
        );
        expect(retriedLocal!.syncStatus, SyncStatus.synced.name);
      },
    );
  });

  test('does not overwrite a remote deletion with a pending update', () async {
    await timeEntryRepository.createManualTimeEntry(
      taskId: taskId,
      syncId: 'stale-update-1',
      userId: userId,
      startedAt: startedAt,
      endedAt: endedAt,
    );

    await syncService.syncTimeEntries(userId);

    final entry = await timeEntryRepository.getTimeEntryBySyncId(
      'stale-update-1',
    );

    expect(entry, isNotNull);

    // Simulate an offline device making a local update.
    await timeEntryRepository.updateManualTimeEntry(
      entryId: entry!.id,
      userId: userId,
      startedAt: DateTime(2026, 12, 20, 12),
      endedAt: DateTime(2026, 12, 20, 13),
    );

    // Another device deletes the session remotely.
    final deletionTime = DateTime(2026, 12, 20, 14);

    await remoteEntries().doc('stale-update-1').update({
      'deletedAt': Timestamp.fromDate(deletionTime),
      'updatedAt': Timestamp.fromDate(deletionTime),
    });

    // The stale device synchronizes.
    await syncService.syncTimeEntries(userId);

    final remote = await remoteEntries().doc('stale-update-1').get();
    final local = await timeEntryRepository.getTimeEntryBySyncId(
      'stale-update-1',
    );

    expect(remote.data()?['deletedAt'], isA<Timestamp>());
    expect((remote.data()?['deletedAt'] as Timestamp).toDate(), deletionTime);

    expect(local, isNotNull);
    expect(local!.deletedAt, deletionTime);
    expect(local.syncStatus, SyncStatus.synced.name);
  });
}
