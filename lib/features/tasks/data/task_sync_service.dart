import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/services/database/app_database.dart';
import 'task_repository.dart';
import '../../../core/sync/sync_status.dart';

class TaskSyncService {
  TaskSyncService({required this._taskRepository, FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final TaskRepository _taskRepository;
  final FirebaseFirestore _firestore;

  Future<void> syncTasks(String userId) async {
    final pendingTasks = await _taskRepository.getPendingSyncTasks(userId);

    for (final task in pendingTasks) {
      await _syncTask(task);
    }

    await _pullRemoteTasks(userId);
  }

  Future<void> _syncTask(Task task) async {
    final document = _firestore
        .collection('users')
        .doc(task.userId)
        .collection('tasks')
        .doc(task.syncId);

    final data = <String, dynamic>{
      'syncId': task.syncId,
      'userId': task.userId,
      'name': task.name,
      'description': task.description,
      'createdAt': Timestamp.fromDate(task.createdAt),
      'updatedAt': Timestamp.fromDate(task.updatedAt),
      'archived': task.archived,
      'favorite': task.favorite,
      'deletedAt': task.deletedAt == null
          ? null
          : Timestamp.fromDate(task.deletedAt!),
      'category': task.category,
      'color': task.color,
      'estimatedDurationSeconds': task.estimatedDurationSeconds,
    };

    switch (task.syncStatus) {
      case 'pendingCreate':
      case 'pendingUpdate':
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
          await _applyRemoteDeletion(task, remoteData);
        } else {
          await _taskRepository.markTaskAsSynced(task.id);
        }

        break;

      case 'pendingDelete':
        final localDeletedAt = task.deletedAt;

        if (localDeletedAt == null) {
          throw StateError('Deleted task ${task.syncId} is missing deletedAt.');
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

              transaction.set(document, data);
              return null;
            });

        if (remoteData != null) {
          await _applyRemoteDeletion(task, remoteData);
        } else {
          await _taskRepository.markTaskAsSynced(task.id);
        }

        break;

      case 'synced':
        break;

      default:
        throw StateError('Unknown task sync status: ${task.syncStatus}');
    }
  }

  Future<void> _applyRemoteDeletion(
    Task task,
    Map<String, dynamic> remoteData,
  ) async {
    final deletedAt = (remoteData['deletedAt'] as Timestamp).toDate();

    final updatedAt =
        (remoteData['updatedAt'] as Timestamp?)?.toDate() ?? deletedAt;

    await _taskRepository.updateFromRemote(
      id: task.id,
      name: task.name,
      description: task.description,
      createdAt: task.createdAt,
      updatedAt: updatedAt,
      archived: task.archived,
      favorite: task.favorite,
      deletedAt: deletedAt,
      category: task.category,
      color: task.color,
      estimatedDurationSeconds: task.estimatedDurationSeconds,
    );
  }

  Future<void> _pullRemoteTasks(String userId) async {
    final snapshot = await _firestore
        .collection('users')
        .doc(userId)
        .collection('tasks')
        .get();

    for (final document in snapshot.docs) {
      final data = document.data();

      final syncId = data['syncId'] as String?;
      final remoteUserId = data['userId'] as String?;
      final name = data['name'] as String?;
      final description = data['description'] as String?;

      final createdAt = (data['createdAt'] as Timestamp?)?.toDate();
      final updatedAt = (data['updatedAt'] as Timestamp?)?.toDate();

      final archived = data['archived'] as bool? ?? false;
      final favorite = data['favorite'] as bool? ?? false;
      final deletedAt = (data['deletedAt'] as Timestamp?)?.toDate();

      final category = data['category'] as String? ?? 'work';
      final color = data['color'] as String? ?? '#7143AC';

      final estimatedDurationSeconds = data['estimatedDurationSeconds'] as int?;

      if (syncId == null ||
          remoteUserId == null ||
          name == null ||
          createdAt == null ||
          updatedAt == null) {
        continue;
      }

      if (remoteUserId != userId) {
        continue;
      }

      final localTask = await _taskRepository.getTaskBySyncId(
        syncId: syncId,
        userId: userId,
      );

      if (localTask == null) {
        await _taskRepository.insertRemoteTask(
          syncId: syncId,
          userId: userId,
          name: name,
          description: description,
          createdAt: createdAt,
          updatedAt: updatedAt,
          archived: archived,
          favorite: favorite,
          deletedAt: deletedAt,
          category: category,
          color: color,
          estimatedDurationSeconds: estimatedDurationSeconds,
        );

        continue;
      }

      // A remote deletion must be applied even if its timestamp
      // is not newer than the local task timestamp.
      if (deletedAt != null) {
        if (localTask.deletedAt != deletedAt &&
            localTask.syncStatus == SyncStatus.synced.name) {
          await _taskRepository.updateFromRemote(
            id: localTask.id,
            name: name,
            description: description,
            createdAt: createdAt,
            updatedAt: updatedAt,
            archived: archived,
            favorite: favorite,
            deletedAt: deletedAt,
            category: category,
            color: color,
            estimatedDurationSeconds: estimatedDurationSeconds,
          );
        }

        continue;
      }

      if (localTask.syncStatus != SyncStatus.synced.name) {
        continue;
      }

      if (!updatedAt.isAfter(localTask.updatedAt)) {
        continue;
      }

      await _taskRepository.updateFromRemote(
        id: localTask.id,
        name: name,
        description: description,
        createdAt: createdAt,
        updatedAt: updatedAt,
        archived: archived,
        favorite: favorite,
        deletedAt: deletedAt,
        category: category,
        color: color,
        estimatedDurationSeconds: estimatedDurationSeconds,
      );
    }
  }
}
