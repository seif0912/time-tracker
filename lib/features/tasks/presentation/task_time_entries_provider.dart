import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/database/app_database.dart';
import '../../authentication/data/current_user_id_provider.dart';
import '../../timer/data/time_entry_providers.dart';

final taskTimeEntriesProvider = FutureProvider.family<List<TimeEntry>, int>((
  ref,
  taskId,
) async {
  final userId = ref.watch(currentUserIdProvider);

  if (userId == null) return [];

  return ref
      .watch(timeEntryRepositoryProvider)
      .getEntriesForTask(userId: userId, taskId: taskId);
});
