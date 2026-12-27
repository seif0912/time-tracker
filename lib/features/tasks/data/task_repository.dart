import 'package:drift/drift.dart';

import '../../../core/services/database/app_database.dart';
import '../../../core/sync/sync_status.dart';

class TaskRepository {
  final AppDatabase database;

  TaskRepository(this.database);

  void _ensureTaskWasUpdated(int updatedRows) {
    if (updatedRows == 0) {
      throw StateError('Task not found or has been deleted.');
    }
  }

  Future<List<Task>> getTasks(String userId) {
    return (database.select(database.tasks)
          ..where(
            (task) =>
                task.userId.equals(userId) &
                task.archived.equals(false) &
                task.deletedAt.isNull(),
          )
          ..orderBy([
            (task) => OrderingTerm(
              expression: task.createdAt,
              mode: OrderingMode.desc,
            ),
          ]))
        .get();
  }

  Future<int> createTask({
    required String name,
    String? description,
    required String syncId,
    required String userId,
    String category = 'work',
    String color = '#7143AC',
    int? estimatedDurationSeconds,
  }) {
    final now = DateTime.now();

    return database
        .into(database.tasks)
        .insert(
          TasksCompanion.insert(
            syncId: syncId,
            userId: userId,
            name: name,
            description: Value(description),
            createdAt: now,
            updatedAt: now,
            syncStatus: SyncStatus.pendingCreate.name,
            category: Value(category),
            color: Value(color),
            estimatedDurationSeconds: Value(estimatedDurationSeconds),
          ),
        );
  }

  Future<void> archiveTask(int id) async {
    final now = DateTime.now();

    final updatedRows =
        await (database.update(
          database.tasks,
        )..where((task) => task.id.equals(id) & task.deletedAt.isNull())).write(
          TasksCompanion(
            archived: const Value(true),
            updatedAt: Value(now),
            syncStatus: Value(SyncStatus.pendingUpdate.name),
          ),
        );

    _ensureTaskWasUpdated(updatedRows);
  }

  /// Returns tasks that have local changes which have not
  /// successfully synchronized with Firebase.
  Future<List<Task>> getPendingSyncTasks(String userId) {
    return (database.select(database.tasks)..where(
          (task) =>
              task.userId.equals(userId) &
              task.syncStatus.isNotValue(SyncStatus.synced.name),
        ))
        .get();
  }

  /// Marks a task as synchronized with Firebase.
  Future<void> markTaskAsSynced(int id) {
    return (database.update(database.tasks)
          ..where((task) => task.id.equals(id)))
        .write(TasksCompanion(syncStatus: Value(SyncStatus.synced.name)));
  }

  Future<Task?> getTaskById(int id) {
    return (database.select(
      database.tasks,
    )..where((task) => task.id.equals(id))).getSingleOrNull();
  }

  Future<Task?> getTaskBySyncId({
    required String syncId,
    required String userId,
  }) {
    return (database.select(database.tasks)..where(
          (task) => task.syncId.equals(syncId) & task.userId.equals(userId),
        ))
        .getSingleOrNull();
  }

  Future<void> insertRemoteTask({
    required String syncId,
    required String userId,
    required String name,
    String? description,
    required DateTime createdAt,
    required DateTime updatedAt,
    required bool archived,
    required bool favorite,
    String category = 'work',
    String color = '#7143AC',
    int? estimatedDurationSeconds,
    DateTime? deletedAt,
  }) async {
    await database
        .into(database.tasks)
        .insert(
          TasksCompanion.insert(
            syncId: syncId,
            userId: userId,
            name: name,
            description: Value(description),
            createdAt: createdAt,
            updatedAt: updatedAt,
            archived: Value(archived),
            favorite: Value(favorite),
            syncStatus: SyncStatus.synced.name,
            deletedAt: Value(deletedAt),
            category: Value(category),
            color: Value(color),
            estimatedDurationSeconds: Value(estimatedDurationSeconds),
          ),
        );
  }

  Future<void> updateFromRemote({
    required int id,
    required String name,
    String? description,
    required DateTime createdAt,
    required DateTime updatedAt,
    required bool archived,
    required bool favorite,
    String category = 'work',
    String color = '#7143AC',
    int? estimatedDurationSeconds,
    DateTime? deletedAt,
  }) async {
    await (database.update(
      database.tasks,
    )..where((task) => task.id.equals(id))).write(
      TasksCompanion(
        name: Value(name),
        description: Value(description),
        createdAt: Value(createdAt),
        updatedAt: Value(updatedAt),
        archived: Value(archived),
        favorite: Value(favorite),
        deletedAt: Value(deletedAt),
        syncStatus: Value(SyncStatus.synced.name),
        category: Value(category),
        color: Value(color),
        estimatedDurationSeconds: Value(estimatedDurationSeconds),
      ),
    );
  }

  Future<void> deleteTask(int id) async {
    final now = DateTime.now();

    final updatedRows =
        await (database.update(
          database.tasks,
        )..where((task) => task.id.equals(id) & task.deletedAt.isNull())).write(
          TasksCompanion(
            deletedAt: Value(now),
            updatedAt: Value(now),
            syncStatus: Value(SyncStatus.pendingDelete.name),
          ),
        );

    _ensureTaskWasUpdated(updatedRows);
  }

  Future<void> updateTask({
    required int id,
    required String name,
    String? description,
    String? category,
    String? color,
    int? estimatedDurationSeconds,
  }) async {
    final now = DateTime.now();

    final updatedRows =
        await (database.update(
          database.tasks,
        )..where((task) => task.id.equals(id) & task.deletedAt.isNull())).write(
          TasksCompanion(
            name: Value(name),
            description: Value(description),
            updatedAt: Value(now),
            syncStatus: Value(SyncStatus.pendingUpdate.name),
            category: category == null ? const Value.absent() : Value(category),
            color: color == null ? const Value.absent() : Value(color),
            estimatedDurationSeconds: estimatedDurationSeconds == null
                ? const Value.absent()
                : Value(estimatedDurationSeconds),
          ),
        );

    _ensureTaskWasUpdated(updatedRows);
  }

  Future<List<Task>> getArchivedTasks(String userId) {
    return (database.select(database.tasks)
          ..where(
            (task) =>
                task.userId.equals(userId) &
                task.archived.equals(true) &
                task.deletedAt.isNull(),
          )
          ..orderBy([
            (task) => OrderingTerm(
              expression: task.updatedAt,
              mode: OrderingMode.desc,
            ),
          ]))
        .get();
  }

  Future<void> restoreTask(int id) async {
    final now = DateTime.now();

    final updatedRows =
        await (database.update(
          database.tasks,
        )..where((task) => task.id.equals(id) & task.deletedAt.isNull())).write(
          TasksCompanion(
            archived: const Value(false),
            updatedAt: Value(now),
            syncStatus: Value(SyncStatus.pendingUpdate.name),
          ),
        );

    _ensureTaskWasUpdated(updatedRows);
  }

  Future<void> toggleFavorite(int id) async {
    final task = await getTaskById(id);

    if (task == null || task.deletedAt != null) {
      throw StateError('Task not found or has been deleted.');
    }

    final updatedRows =
        await (database.update(
          database.tasks,
        )..where((task) => task.id.equals(id) & task.deletedAt.isNull())).write(
          TasksCompanion(
            favorite: Value(!task.favorite),
            updatedAt: Value(DateTime.now()),
            syncStatus: Value(SyncStatus.pendingUpdate.name),
          ),
        );

    _ensureTaskWasUpdated(updatedRows);
  }

  Future<List<Task>> getAllTasksForUser(String userId) {
    return (database.select(
      database.tasks,
    )..where((task) => task.userId.equals(userId))).get();
  }

  Future<void> setTaskCompleted(int id, bool completed) async {
    final now = DateTime.now();

    final updatedRows =
        await (database.update(
          database.tasks,
        )..where((task) => task.id.equals(id) & task.deletedAt.isNull())).write(
          TasksCompanion(
            completed: Value(completed),
            updatedAt: Value(now),
            syncStatus: Value(SyncStatus.pendingUpdate.name),
          ),
        );

    _ensureTaskWasUpdated(updatedRows);
  }
}
