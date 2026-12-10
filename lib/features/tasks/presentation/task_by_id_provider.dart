import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/database/app_database.dart';
import 'archived_tasks_provider.dart';
import 'task_controller.dart';

final taskByIdProvider = FutureProvider.family<Task?, int>((ref, taskId) async {
  final activeTasks = await ref.watch(taskControllerProvider.future);

  for (final task in activeTasks) {
    if (task.id == taskId) return task;
  }

  final archivedTasks = await ref.watch(archivedTasksProvider.future);

  for (final task in archivedTasks) {
    if (task.id == taskId) return task;
  }

  return null;
});
