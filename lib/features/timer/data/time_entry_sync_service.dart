import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/services/database/app_database.dart';
// import '../../../core/sync/sync_status.dart';
import '../../tasks/data/task_repository.dart';
import 'time_entry_repository.dart';

class TimeEntrySyncService {
  TimeEntrySyncService({
    required this._timeEntryRepository,
    required this._taskRepository,
    FirebaseFirestore? firestore,
  }) : _firestore = firestore ?? FirebaseFirestore.instance;

  final TimeEntryRepository _timeEntryRepository;
  final TaskRepository _taskRepository;
  final FirebaseFirestore _firestore;

  Future<void> syncTimeEntries(String userId) async {
    // 1. Push pending parent sessions.
    final pendingEntries = await _timeEntryRepository.getPendingSyncEntries(
      userId,
    );

    for (final entry in pendingEntries) {
      await _syncTimeEntry(entry);
    }

    // 2. Push segments for all active local sessions.
    // This also retries segment uploads if an earlier sync failed.
    final localEntries = await _timeEntryRepository.getEntriesForUser(userId);

    for (final entry in localEntries) {
      await _pushSegmentsForEntry(entry);
    }

    // 3. Pull remote parent sessions and their segments.
    await _pullRemoteTimeEntries(userId);
  }

  Future<void> _syncTimeEntry(TimeEntry entry) async {
    final document = _firestore
        .collection('users')
        .doc(entry.userId)
        .collection('timeEntries')
        .doc(entry.syncId);

    switch (entry.syncStatus) {
      case 'pendingCreate':
      case 'pendingUpdate':
        final task = await _taskRepository.getTaskById(entry.taskId);

        if (task == null) {
          throw StateError(
            'Cannot sync time entry ${entry.syncId}: '
            'task ${entry.taskId} was not found.',
          );
        }

        final data = <String, dynamic>{
          'syncId': entry.syncId,
          'userId': entry.userId,
          'taskSyncId': task.syncId,
          'source': entry.source,
          'startedAt': Timestamp.fromDate(entry.startedAt),
          'endedAt': entry.endedAt == null
              ? null
              : Timestamp.fromDate(entry.endedAt!),
          'durationSeconds': entry.durationSeconds,
          'createdAt': Timestamp.fromDate(entry.createdAt),
          'updatedAt': Timestamp.fromDate(entry.updatedAt),
          'deletedAt': entry.deletedAt == null
              ? null
              : Timestamp.fromDate(entry.deletedAt!),
        };

        final remoteData = await _firestore
            .runTransaction<Map<String, dynamic>?>((transaction) async {
              final snapshot = await transaction.get(document);

              if (snapshot.exists) {
                final existingData = snapshot.data();

                if (existingData != null &&
                    existingData['deletedAt'] is Timestamp) {
                  return existingData;
                }
              }

              transaction.set(document, data);
              return null;
            });

        if (remoteData != null) {
          final remoteDeletedAt = (remoteData['deletedAt'] as Timestamp)
              .toDate();

          final remoteUpdatedAt =
              (remoteData['updatedAt'] as Timestamp?)?.toDate() ??
              remoteDeletedAt;

          await _timeEntryRepository.updateFromRemote(
            id: entry.id,
            taskId: entry.taskId,
            source: entry.source,
            startedAt: entry.startedAt,
            endedAt: entry.endedAt,
            durationSeconds: entry.durationSeconds,
            createdAt: entry.createdAt,
            updatedAt: remoteUpdatedAt,
            deletedAt: remoteDeletedAt,
          );
        } else {
          await _timeEntryRepository.markTimeEntryAsSynced(entry.id);
        }

        break;

      case 'pendingDelete':
        final localDeletedAt = entry.deletedAt;

        if (localDeletedAt == null) {
          throw StateError(
            'Pending deletion for time entry ${entry.id} has no deletedAt.',
          );
        }

        final remoteData = await _firestore
            .runTransaction<Map<String, dynamic>?>((transaction) async {
              final snapshot = await transaction.get(document);

              if (snapshot.exists) {
                final existingData = snapshot.data();

                if (existingData != null &&
                    existingData['deletedAt'] is Timestamp) {
                  return existingData;
                }
              }

              transaction.set(document, {
                'syncId': entry.syncId,
                'userId': entry.userId,
                'source': entry.source,
                'updatedAt': Timestamp.fromDate(entry.updatedAt),
                'deletedAt': Timestamp.fromDate(localDeletedAt),
              }, SetOptions(merge: true));

              return null;
            });

        if (remoteData != null) {
          final remoteDeletedAt = (remoteData['deletedAt'] as Timestamp)
              .toDate();

          await _timeEntryRepository.updateFromRemote(
            id: entry.id,
            taskId: entry.taskId,
            startedAt: entry.startedAt,
            endedAt: entry.endedAt,
            durationSeconds: entry.durationSeconds,
            createdAt: entry.createdAt,
            updatedAt: remoteData['updatedAt'] is Timestamp
                ? (remoteData['updatedAt'] as Timestamp).toDate()
                : remoteDeletedAt,
            source: entry.source,
            deletedAt: remoteDeletedAt,
          );
        } else {
          await _timeEntryRepository.markTimeEntryAsSynced(entry.id);
        }

        break;

      case 'synced':
        break;

      default:
        throw StateError('Unknown time entry sync status: ${entry.syncStatus}');
    }
  }

  Future<void> _pullRemoteTimeEntries(String userId) async {
    final remoteEntries = await _firestore
        .collection('users')
        .doc(userId)
        .collection('timeEntries')
        .get();

    for (final document in remoteEntries.docs) {
      final data = document.data();

      final syncId = data['syncId'];
      final remoteUserId = data['userId'];

      // The document must identify the expected session and owner.
      if (syncId is! String || syncId.isEmpty || remoteUserId != userId) {
        continue;
      }

      final localEntry = await _timeEntryRepository.getTimeEntryBySyncId(
        syncId,
      );

      final deletedAtValue = data['deletedAt'];
      final deletedAt = deletedAtValue is Timestamp
          ? deletedAtValue.toDate()
          : null;

      final updatedAtValue = data['updatedAt'];
      final remoteUpdatedAt = updatedAtValue is Timestamp
          ? updatedAtValue.toDate()
          : deletedAt;

      // Handle tombstones before validating normal session fields.
      //
      // A deletion document may contain only syncId, userId,
      // updatedAt, and deletedAt. It must still cancel the local entry.
      if (deletedAt != null) {
        if (localEntry == null) {
          continue;
        }

        // Never overwrite a local change that has not synced yet.
        if (localEntry.syncStatus != 'synced') {
          continue;
        }

        // A tombstone is authoritative for a synced local entry.
        await _timeEntryRepository.updateFromRemote(
          id: localEntry.id,
          taskId: localEntry.taskId,
          startedAt: localEntry.startedAt,
          endedAt: localEntry.endedAt,
          durationSeconds: localEntry.durationSeconds,
          source: data['source'] is String
              ? data['source'] as String
              : localEntry.source,
          createdAt: localEntry.createdAt,
          updatedAt: remoteUpdatedAt ?? deletedAt,
          deletedAt: deletedAt,
        );

        continue;
      }

      // Normal, non-deleted remote entry validation.
      final taskSyncId = data['taskSyncId'];
      final source = data['source'];
      final startedAtValue = data['startedAt'];
      final endedAtValue = data['endedAt'];
      final durationSeconds = data['durationSeconds'];
      final createdAtValue = data['createdAt'];

      if (taskSyncId is! String ||
          taskSyncId.isEmpty ||
          source is! String ||
          startedAtValue is! Timestamp ||
          createdAtValue is! Timestamp ||
          updatedAtValue is! Timestamp ||
          durationSeconds is! int) {
        continue;
      }

      final task = await _taskRepository.getTaskBySyncId(
        syncId: taskSyncId,
        userId: userId,
      );

      // Keep the remote entry until its task is available locally.
      if (task == null) {
        continue;
      }

      final startedAt = startedAtValue.toDate();
      final endedAt = endedAtValue is Timestamp ? endedAtValue.toDate() : null;
      final createdAt = createdAtValue.toDate();
      final updatedAt = updatedAtValue.toDate();

      if (localEntry == null) {
        await _timeEntryRepository.insertRemoteTimeEntry(
          syncId: syncId,
          userId: userId,
          taskId: task.id,
          source: source,
          startedAt: startedAt,
          endedAt: endedAt,
          durationSeconds: durationSeconds,
          createdAt: createdAt,
          updatedAt: updatedAt,
        );

        final insertedEntry = await _timeEntryRepository.getTimeEntryBySyncId(
          syncId,
        );

        if (insertedEntry != null) {
          await _pullSegmentsForEntry(userId: userId, entry: insertedEntry);
        }

        continue;
      }

      // Never resurrect a locally deleted session from a live remote record.
      // Local deletion remains authoritative even if the remote version is newer.
      if (localEntry.deletedAt != null) {
        continue;
      }

      // Do not overwrite local changes waiting to be uploaded.
      if (localEntry.syncStatus != 'synced') {
        continue;
      }

      // Only apply a newer remote version.
      if (!updatedAt.isAfter(localEntry.updatedAt)) {
        continue;
      }

      await _timeEntryRepository.updateFromRemote(
        id: localEntry.id,
        taskId: task.id,
        startedAt: startedAt,
        endedAt: endedAt,
        durationSeconds: durationSeconds,
        source: source,
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: null,
      );

      await _pullSegmentsForEntry(userId: userId, entry: localEntry);
    }
  }

  Future<void> _pushSegmentsForEntry(TimeEntry entry) async {
    if (entry.deletedAt != null) return;

    final segments = await _timeEntryRepository.getSegmentsForSession(
      userId: entry.userId,
      sessionSyncId: entry.syncId,
    );

    final collection = _firestore
        .collection('users')
        .doc(entry.userId)
        .collection('timeEntries')
        .doc(entry.syncId)
        .collection('segments');

    for (final segment in segments) {
      final syncId = segment.syncId;

      if (syncId == null || syncId.isEmpty) {
        throw StateError('Segment ${segment.id} has no syncId.');
      }

      await collection.doc(syncId).set({
        'syncId': syncId,
        'userId': segment.userId,
        'sessionSyncId': entry.syncId,
        'taskSyncId': (await _taskRepository.getTaskById(
          segment.taskId,
        ))?.syncId,
        'startedAt': Timestamp.fromDate(segment.startedAt),
        'endedAt': Timestamp.fromDate(segment.endedAt),
        'durationSeconds': segment.durationSeconds,
      });
    }
  }

  Future<void> _pullSegmentsForEntry({
    required String userId,
    required TimeEntry entry,
  }) async {
    if (entry.deletedAt != null) return;

    final remoteSegments = await _firestore
        .collection('users')
        .doc(userId)
        .collection('timeEntries')
        .doc(entry.syncId)
        .collection('segments')
        .get();

    for (final document in remoteSegments.docs) {
      final data = document.data();

      final syncId = data['syncId'];
      final remoteUserId = data['userId'];
      final sessionSyncId = data['sessionSyncId'];
      final taskSyncId = data['taskSyncId'];
      final startedAtValue = data['startedAt'];
      final endedAtValue = data['endedAt'];
      final durationSeconds = data['durationSeconds'];

      if (syncId is! String ||
          syncId.isEmpty ||
          remoteUserId != userId ||
          sessionSyncId != entry.syncId ||
          taskSyncId is! String ||
          startedAtValue is! Timestamp ||
          endedAtValue is! Timestamp ||
          durationSeconds is! int ||
          durationSeconds <= 0) {
        continue;
      }

      final task = await _taskRepository.getTaskBySyncId(
        syncId: taskSyncId,
        userId: userId,
      );

      if (task == null) continue;

      await _timeEntryRepository.upsertRemoteTimeEntrySegment(
        syncId: syncId,
        userId: userId,
        taskId: task.id,
        sessionSyncId: entry.syncId,
        timeEntryId: entry.id,
        startedAt: startedAtValue.toDate(),
        endedAt: endedAtValue.toDate(),
        durationSeconds: durationSeconds,
      );
    }
  }
}
