import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/database/app_database.dart';
import 'task_controller.dart';

final archivedTasksProvider = FutureProvider<List<Task>>((ref) {
  return ref.read(taskControllerProvider.notifier).getArchivedTasks();
});
