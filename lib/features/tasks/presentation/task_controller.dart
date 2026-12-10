import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:async';
import '../../../core/analytics/analytics_service.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/errors/error_handler.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/services/database/app_database.dart';
import '../../../core/sync/sync_providers.dart';
import '../../authentication/data/auth_providers.dart';
import '../data/task_providers.dart';
import '../data/task_sync_providers.dart';
import '../../../core/sync/sync_controller.dart';

import '../../timer/presentation/timer_controller.dart';
import 'selected_task_provider.dart';
import '../../timer/data/time_entry_providers.dart';

final taskControllerProvider =
    AsyncNotifierProvider<TaskController, List<Task>>(TaskController.new);

class TaskController extends AsyncNotifier<List<Task>> {
  @override
  Future<List<Task>> build() async {
    ref.watch(authStateChangesProvider);

    try {
      return await _loadTasks();
    } catch (error, stackTrace) {
      AppLogger.error(
        'Failed to load tasks',
        error: error,
        stackTrace: stackTrace,
      );

      throw ErrorHandler.handle(error, stackTrace);
    }
  }

  Future<List<Task>> _loadTasks() {
    final authRepository = ref.read(authRepositoryProvider);
    final user = authRepository.currentUser;

    if (user == null) {
      return Future.value([]);
    }

    final repository = ref.read(taskRepositoryProvider);

    return repository.getTasks(user.uid);
  }

  Future<bool> createTask({
    required String name,
    String? description,
    String category = 'work',
    String color = '#7143AC',
    int? estimatedDurationSeconds,
  }) async {
    if (name.trim().isEmpty) {
      return false;
    }

    final user = ref.read(authRepositoryProvider).currentUser;

    if (user == null) {
      return false;
    }

    try {
      final repository = ref.read(taskRepositoryProvider);
      final syncId = ref.read(syncIdGeneratorProvider).generate();

      await repository.createTask(
        name: name.trim(),
        description: description,
        syncId: syncId,
        userId: user.uid,
        category: category,
        color: color,
        estimatedDurationSeconds: estimatedDurationSeconds,
      );

      AppLogger.info('Task created: ${name.trim()}');
      AnalyticsService.instance.logEvent('task_created');

      state = AsyncData(await _loadTasks());

      unawaited(
        _syncTasksInBackground(user.uid, 'created task: ${name.trim()}'),
      );

      return true;
    } catch (error, stackTrace) {
      AppLogger.error(
        'Failed to create task',
        error: error,
        stackTrace: stackTrace,
      );

      state = AsyncError(ErrorHandler.handle(error, stackTrace), stackTrace);
      return false;
    }
  }

  Future<void> archiveTask(int id) async {
    try {
      // Stop and save any active timer before archiving.
      await ref.read(timerControllerProvider.notifier).stop(id);

      // Clear selection if this task was selected.
      if (ref.read(selectedTaskIdProvider) == id) {
        ref.read(selectedTaskIdProvider.notifier).select(null);
      }

      final repository = ref.read(taskRepositoryProvider);
      await repository.archiveTask(id);

      AppLogger.info('Task archived: $id');
      AnalyticsService.instance.logEvent('task_archived');

      // Refresh both task lists and historical recent entries.
      ref.invalidate(userTasksProvider);
      ref.invalidate(recentlyTrackedTasksProvider);

      // Refresh the controller's own task state.
      state = AsyncData(await _loadTasks());

      final user = ref.read(authRepositoryProvider).currentUser;

      if (user != null) {
        unawaited(_syncTasksInBackground(user.uid, 'archived task: $id'));
      }
    } catch (error, stackTrace) {
      AppLogger.error(
        'Failed to archive task: $id',
        error: error,
        stackTrace: stackTrace,
      );

      state = AsyncError(ErrorHandler.handle(error, stackTrace), stackTrace);
    }
  }

  Future<void> refresh() async {
    final user = ref.read(authRepositoryProvider).currentUser;

    if (user == null) {
      return;
    }

    try {
      await ref.read(syncControllerProvider.notifier).sync();

      state = AsyncData(await _loadTasks());
    } catch (error, stackTrace) {
      AppLogger.error(
        'Failed to refresh tasks',
        error: error,
        stackTrace: stackTrace,
      );

      state = AsyncError(ErrorHandler.handle(error, stackTrace), stackTrace);
    }
  }

  Future<void> deleteTask(int id) async {
    try {
      // Stop and save any active timer before deleting.
      await ref.read(timerControllerProvider.notifier).stop(id);

      // Clear selection only if this task was selected.
      final selectedTask = ref.read(selectedTaskIdProvider.notifier);
      if (ref.read(selectedTaskIdProvider) == id) {
        selectedTask.select(null);
      }

      final repository = ref.read(taskRepositoryProvider);
      await repository.deleteTask(id);

      AppLogger.info('Task deleted: $id');
      ref.invalidate(userTasksProvider);
      ref.invalidate(recentlyTrackedTasksProvider);
      state = AsyncData(await _loadTasks());

      final user = ref.read(authRepositoryProvider).currentUser;
      if (user != null) {
        unawaited(_syncTasksInBackground(user.uid, 'deleted task: $id'));
      }
    } catch (error, stackTrace) {
      AppLogger.error(
        'Failed to delete task: $id',
        error: error,
        stackTrace: stackTrace,
      );

      state = AsyncError(ErrorHandler.handle(error, stackTrace), stackTrace);
    }
  }

  Future<void> _syncTasksInBackground(String userId, String operation) async {
    try {
      await ref.read(taskSyncServiceProvider).syncTasks(userId);
    } catch (error, stackTrace) {
      AppLogger.error(
        'Failed to sync $operation',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> updateTask({
    required int id,
    required String name,
    String? description,
    String? category,
    String? color,
    int? estimatedDurationSeconds,
  }) async {
    if (name.trim().isEmpty) {
      state = AsyncError(
        const ValidationException('Task name cannot be empty.'),
        StackTrace.current,
      );
      return;
    }

    try {
      final repository = ref.read(taskRepositoryProvider);

      await repository.updateTask(
        id: id,
        name: name.trim(),
        description: description?.trim(),
        category: category,
        color: color,
        estimatedDurationSeconds: estimatedDurationSeconds,
      );

      AppLogger.info('Task updated: $id');
      AnalyticsService.instance.logEvent('task_updated');

      state = AsyncData(await _loadTasks());

      final user = ref.read(authRepositoryProvider).currentUser;

      if (user != null) {
        unawaited(_syncTasksInBackground(user.uid, 'updated task: $id'));
      }
    } catch (error, stackTrace) {
      AppLogger.error(
        'Failed to update task: $id',
        error: error,
        stackTrace: stackTrace,
      );

      state = AsyncError(ErrorHandler.handle(error, stackTrace), stackTrace);
    }
  }

  Future<void> restoreTask(int id) async {
    try {
      final repository = ref.read(taskRepositoryProvider);

      await repository.restoreTask(id);

      AppLogger.info('Task restored: $id');
      AnalyticsService.instance.logEvent('task_restored');

      // Refresh Home immediately.
      ref.invalidate(userTasksProvider);
      ref.invalidate(recentlyTrackedTasksProvider);

      // Refresh the controller's own task state.
      state = AsyncData(await _loadTasks());

      final user = ref.read(authRepositoryProvider).currentUser;

      if (user != null) {
        unawaited(_syncTasksInBackground(user.uid, 'restored task: $id'));
      }
    } catch (error, stackTrace) {
      AppLogger.error(
        'Failed to restore task: $id',
        error: error,
        stackTrace: stackTrace,
      );

      state = AsyncError(ErrorHandler.handle(error, stackTrace), stackTrace);
    }
  }

  Future<List<Task>> getArchivedTasks() async {
    final user = ref.read(authRepositoryProvider).currentUser;

    if (user == null) {
      return [];
    }

    try {
      final repository = ref.read(taskRepositoryProvider);
      return await repository.getArchivedTasks(user.uid);
    } catch (error, stackTrace) {
      AppLogger.error(
        'Failed to load archived tasks',
        error: error,
        stackTrace: stackTrace,
      );

      throw ErrorHandler.handle(error, stackTrace);
    }
  }

  Future<void> toggleFavorite(int id) async {
    try {
      final repository = ref.read(taskRepositoryProvider);

      await repository.toggleFavorite(id);

      AppLogger.info('Task favorite toggled: $id');
      AnalyticsService.instance.logEvent('task_favorite_toggled');

      state = AsyncData(await _loadTasks());

      final user = ref.read(authRepositoryProvider).currentUser;

      if (user != null) {
        try {
          await ref.read(taskSyncServiceProvider).syncTasks(user.uid);
        } catch (error, stackTrace) {
          AppLogger.error(
            'Failed to sync favorite change: $id',
            error: error,
            stackTrace: stackTrace,
          );
        }
      }
    } catch (error, stackTrace) {
      AppLogger.error(
        'Failed to toggle task favorite: $id',
        error: error,
        stackTrace: stackTrace,
      );

      state = AsyncError(ErrorHandler.handle(error, stackTrace), stackTrace);
    }
  }

  Future<void> setTaskCompleted(int id, bool completed) async {
    try {
      final repository = ref.read(taskRepositoryProvider);

      await repository.setTaskCompleted(id, completed);

      AppLogger.info('Task ${completed ? 'completed' : 'reopened'}: $id');

      AnalyticsService.instance.logEvent(
        completed ? 'task_completed' : 'task_reopened',
      );

      state = AsyncData(await _loadTasks());

      final user = ref.read(authRepositoryProvider).currentUser;
      if (user != null) {
        try {
          await ref.read(taskSyncServiceProvider).syncTasks(user.uid);
        } catch (error, stackTrace) {
          AppLogger.error(
            'Failed to sync task completion change: $id',
            error: error,
            stackTrace: stackTrace,
          );
        }
      }
    } catch (error, stackTrace) {
      AppLogger.error(
        'Failed to update task completion: $id',
        error: error,
        stackTrace: stackTrace,
      );

      state = AsyncError(ErrorHandler.handle(error, stackTrace), stackTrace);
    }
  }

  Future<void> completeTask(int id) => setTaskCompleted(id, true);
}
