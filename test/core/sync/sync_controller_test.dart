import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/native.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:time_tracker/core/services/database/app_database.dart';
import 'package:time_tracker/core/services/database/database_provider.dart';
import 'package:time_tracker/core/sync/connectivity_provider.dart';
import 'package:time_tracker/core/sync/connectivity_service.dart';
import 'package:time_tracker/core/sync/sync_controller.dart';

import 'package:time_tracker/features/authentication/data/auth_providers.dart';
import 'package:time_tracker/features/authentication/data/auth_repository.dart';

import 'package:time_tracker/features/tasks/data/task_providers.dart';
import 'package:time_tracker/features/tasks/data/task_repository.dart';
import 'package:time_tracker/features/tasks/data/task_sync_providers.dart';
import 'package:time_tracker/features/tasks/data/task_sync_service.dart';

import 'package:time_tracker/features/timer/data/time_entry_providers.dart';
import 'package:time_tracker/features/timer/data/time_entry_repository.dart';
import 'package:time_tracker/features/timer/data/time_entry_sync_providers.dart';
import 'package:time_tracker/features/timer/data/time_entry_sync_service.dart';

// -----------------------------------------------------------------------------
// Fakes
// -----------------------------------------------------------------------------

class FakeUser implements User {
  FakeUser(this.uid);

  @override
  final String uid;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    return super.noSuchMethod(invocation);
  }
}

class FakeAuthRepository implements AuthRepository {
  final StreamController<User?> controller = StreamController<User?>.broadcast(
    sync: true,
  );

  User? _currentUser;

  @override
  User? get currentUser => _currentUser;

  @override
  Stream<User?> get authStateChanges => controller.stream;

  void emitUser(User? user) {
    _currentUser = user;
    controller.add(user);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    return super.noSuchMethod(invocation);
  }

  Future<void> dispose() => controller.close();
}

class FakeTaskSyncService extends TaskSyncService {
  FakeTaskSyncService({required super.taskRepository})
    : super(firestore: FakeFirebaseFirestore());

  final List<String> syncedUserIds = [];

  Completer<void>? syncCompleter;

  @override
  Future<void> syncTasks(String userId) async {
    syncedUserIds.add(userId);

    final completer = syncCompleter;
    if (completer != null) {
      await completer.future;
    }
  }
}

class FakeTimeEntrySyncService extends TimeEntrySyncService {
  FakeTimeEntrySyncService({
    required super.timeEntryRepository,
    required super.taskRepository,
  }) : super(firestore: FakeFirebaseFirestore());

  final List<String> syncedUserIds = [];

  @override
  Future<void> syncTimeEntries(String userId) async {
    syncedUserIds.add(userId);
  }
}

class FailingTaskSyncService extends TaskSyncService {
  FailingTaskSyncService({required super.taskRepository})
    : super(firestore: FakeFirebaseFirestore());

  bool called = false;

  @override
  Future<void> syncTasks(String userId) async {
    called = true;
    throw Exception('Test sync failure');
  }
}

// -----------------------------------------------------------------------------
// Test environment
// -----------------------------------------------------------------------------

class SyncTestEnvironment {
  late final AppDatabase database = AppDatabase.forTesting(
    NativeDatabase.memory(),
  );

  late final TaskRepository taskRepository = TaskRepository(database);

  late final TimeEntryRepository timeEntryRepository = TimeEntryRepository(
    database,
  );

  late final FakeAuthRepository authRepository = FakeAuthRepository();

  late final StreamController<List<ConnectivityResult>> connectivityController =
      StreamController<List<ConnectivityResult>>.broadcast(sync: true);

  late final FakeTaskSyncService taskSyncService = FakeTaskSyncService(
    taskRepository: taskRepository,
  );

  late final FakeTimeEntrySyncService timeEntrySyncService =
      FakeTimeEntrySyncService(
        timeEntryRepository: timeEntryRepository,
        taskRepository: taskRepository,
      );

  late final ProviderContainer container = ProviderContainer(
    overrides: [
      databaseProvider.overrideWith((ref) => database),

      taskRepositoryProvider.overrideWith((ref) => taskRepository),

      timeEntryRepositoryProvider.overrideWith((ref) => timeEntryRepository),

      authRepositoryProvider.overrideWith((ref) => authRepository),

      connectivityServiceProvider.overrideWith(
        (ref) => ConnectivityService(
          connectivityChanges: connectivityController.stream,
        ),
      ),

      taskSyncServiceProvider.overrideWith((ref) => taskSyncService),

      timeEntrySyncServiceProvider.overrideWith((ref) => timeEntrySyncService),
    ],
  );

  late Future<void> _buildFuture;

  Future<void> start() async {
    _buildFuture = container.read(syncControllerProvider.future);

    // Allow SyncController to subscribe to the auth stream.
    await Future<void>.delayed(Duration.zero);
  }

  Future<void> finishInitialBuild() => _buildFuture;

  Future<void> dispose() async {
    container.dispose();

    await authRepository.dispose();
    await connectivityController.close();
    await database.close();
  }
}

// -----------------------------------------------------------------------------
// Tests
// -----------------------------------------------------------------------------

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SyncController', () {
    late SyncTestEnvironment environment;

    setUp(() {
      environment = SyncTestEnvironment();
    });

    tearDown(() async {
      await environment.dispose();
    });

    test(
      'syncs once after the initial authenticated state is received',
      () async {
        await environment.start();

        environment.authRepository.emitUser(FakeUser('user-1'));

        await environment.finishInitialBuild();

        expect(environment.taskSyncService.syncedUserIds, ['user-1']);

        expect(environment.timeEntrySyncService.syncedUserIds, ['user-1']);
      },
    );

    test('does not sync when the initial user is signed out', () async {
      await environment.start();

      environment.authRepository.emitUser(null);

      await environment.finishInitialBuild();

      expect(environment.taskSyncService.syncedUserIds, isEmpty);

      expect(environment.timeEntrySyncService.syncedUserIds, isEmpty);
    });

    test(
      'syncs when a user signs in after the initial signed-out state',
      () async {
        await environment.start();

        environment.authRepository.emitUser(null);

        await environment.finishInitialBuild();

        environment.authRepository.emitUser(FakeUser('user-2'));

        await Future<void>.delayed(Duration.zero);

        expect(environment.taskSyncService.syncedUserIds, ['user-2']);

        expect(environment.timeEntrySyncService.syncedUserIds, ['user-2']);
      },
    );

    test('syncs again when connectivity is restored', () async {
      await environment.start();

      environment.authRepository.emitUser(FakeUser('user-1'));

      await environment.finishInitialBuild();

      environment.connectivityController.add([ConnectivityResult.none]);

      await Future<void>.delayed(Duration.zero);

      expect(environment.taskSyncService.syncedUserIds.length, 1);

      environment.connectivityController.add([ConnectivityResult.wifi]);

      await Future<void>.delayed(Duration.zero);

      expect(environment.taskSyncService.syncedUserIds.length, 2);

      expect(environment.timeEntrySyncService.syncedUserIds.length, 2);
    });

    test('does not run time-entry sync if task sync throws', () async {
      final failingService = FailingTaskSyncService(
        taskRepository: environment.taskRepository,
      );

      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWith((ref) => environment.database),

          taskRepositoryProvider.overrideWith(
            (ref) => environment.taskRepository,
          ),

          timeEntryRepositoryProvider.overrideWith(
            (ref) => environment.timeEntryRepository,
          ),

          authRepositoryProvider.overrideWith(
            (ref) => environment.authRepository,
          ),

          connectivityServiceProvider.overrideWith(
            (ref) => ConnectivityService(
              connectivityChanges: environment.connectivityController.stream,
            ),
          ),

          taskSyncServiceProvider.overrideWith((ref) => failingService),

          timeEntrySyncServiceProvider.overrideWith(
            (ref) => environment.timeEntrySyncService,
          ),
        ],
      );

      addTearDown(container.dispose);

      final buildFuture = container.read(syncControllerProvider.future);

      await Future<void>.delayed(Duration.zero);

      environment.authRepository.emitUser(FakeUser('user-1'));

      await buildFuture;

      expect(failingService.called, isTrue);

      expect(environment.timeEntrySyncService.syncedUserIds, isEmpty);
    });
  });
}
