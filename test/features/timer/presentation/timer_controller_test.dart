import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:time_tracker/core/services/database/app_database.dart';
import 'package:time_tracker/core/services/database/database_provider.dart';
import 'package:time_tracker/features/authentication/data/current_user_id_provider.dart';
import 'package:time_tracker/features/tasks/data/task_repository.dart';
import 'package:time_tracker/features/timer/data/active_timer_providers.dart';
import 'package:time_tracker/features/timer/data/active_timer_repository.dart';
import 'package:time_tracker/features/timer/data/time_entry_providers.dart';
import 'package:time_tracker/features/timer/data/time_entry_repository.dart';
import 'package:time_tracker/features/timer/domain/timer_state.dart';
import 'package:time_tracker/features/timer/presentation/timer_controller.dart';

class TimerTestEnvironment {
  final AppDatabase database;
  final ProviderContainer container;
  final ActiveTimerRepository activeTimerRepository;
  final TimeEntryRepository timeEntryRepository;
  final TaskRepository taskRepository;

  TimerTestEnvironment({
    required this.database,
    required this.container,
    required this.activeTimerRepository,
    required this.timeEntryRepository,
    required this.taskRepository,
  });

  Future<int> createTask({int taskNumber = 1}) {
    return taskRepository.createTask(
      name: 'Test Task $taskNumber',
      syncId: 'test-task-sync-$taskNumber',
      userId: 'test-user',
    );
  }

  Future<void> dispose() async {
    container.dispose();
    await database.close();
  }
}

Future<TimerTestEnvironment> createTimerTestEnvironment({
  String? userId = 'test-user',
}) async {
  final database = AppDatabase.forTesting(NativeDatabase.memory());

  final activeTimerRepository = ActiveTimerRepository(database);
  final timeEntryRepository = TimeEntryRepository(database);
  final taskRepository = TaskRepository(database);

  final container = ProviderContainer(
    overrides: [
      currentUserIdProvider.overrideWithValue(userId),
      databaseProvider.overrideWithValue(database),
      activeTimerRepositoryProvider.overrideWithValue(activeTimerRepository),
      timeEntryRepositoryProvider.overrideWithValue(timeEntryRepository),
    ],
  );

  return TimerTestEnvironment(
    database: database,
    container: container,
    activeTimerRepository: activeTimerRepository,
    timeEntryRepository: timeEntryRepository,
    taskRepository: taskRepository,
  );
}

void main() {
  group('TimerController', () {
    test('starts with an empty state', () async {
      final env = await createTimerTestEnvironment(userId: null);
      addTearDown(env.dispose);

      final state = env.container.read(timerControllerProvider);

      expect(state.sessions, isEmpty);
      expect(state.runningSession, isNull);
    });

    test('start creates a running session with a stable ID', () async {
      final env = await createTimerTestEnvironment(userId: null);
      addTearDown(env.dispose);

      final taskId = await env.createTask();
      final controller = env.container.read(timerControllerProvider.notifier);

      await controller.start(taskId: taskId);

      final state = env.container.read(timerControllerProvider);
      final session = state.sessionForTask(taskId);

      expect(session, isNotNull);
      expect(session!.status, TimerStatus.running);
      expect(session.taskId, taskId);
      expect(session.startedAt, isNotNull);
      expect(session.currentSegmentStartedAt, isNotNull);
      expect(session.sessionSyncId, isNotEmpty);
      expect(state.hasRunningSession, isTrue);
    });

    test('cannot start another task while a timer is running', () async {
      final env = await createTimerTestEnvironment();
      addTearDown(env.dispose);

      final task1Id = await env.createTask(taskNumber: 1);
      final task2Id = await env.createTask(taskNumber: 2);

      final controller = env.container.read(timerControllerProvider.notifier);

      await controller.start(taskId: task1Id);
      await controller.start(taskId: task2Id);

      final state = env.container.read(timerControllerProvider);

      expect(state.sessions, hasLength(1));
      expect(state.sessionForTask(task1Id), isNotNull);
      expect(state.sessionForTask(task2Id), isNull);
    });

    test('pause changes a running session to paused', () async {
      final env = await createTimerTestEnvironment(userId: null);
      addTearDown(env.dispose);

      final taskId = await env.createTask();
      final controller = env.container.read(timerControllerProvider.notifier);

      await controller.start(taskId: taskId);

      final originalId = env.container
          .read(timerControllerProvider)
          .sessionForTask(taskId)!
          .sessionSyncId;

      controller.pause(taskId);

      final session = env.container
          .read(timerControllerProvider)
          .sessionForTask(taskId);

      expect(session, isNotNull);
      expect(session!.status, TimerStatus.paused);
      expect(session.currentSegmentStartedAt, isNull);
      expect(session.currentElapsedSeconds, 0);
      expect(session.sessionSyncId, originalId);
    });

    test('resume changes a paused session back to running', () async {
      final env = await createTimerTestEnvironment(userId: null);
      addTearDown(env.dispose);

      final taskId = await env.createTask();
      final controller = env.container.read(timerControllerProvider.notifier);

      await controller.start(taskId: taskId);
      controller.pause(taskId);

      final originalId = env.container
          .read(timerControllerProvider)
          .sessionForTask(taskId)!
          .sessionSyncId;

      await controller.resume(taskId);

      final session = env.container
          .read(timerControllerProvider)
          .sessionForTask(taskId);

      expect(session, isNotNull);
      expect(session!.status, TimerStatus.running);
      expect(session.currentSegmentStartedAt, isNotNull);
      expect(session.sessionSyncId, originalId);
    });

    test('reset removes the session', () async {
      final env = await createTimerTestEnvironment(userId: null);
      addTearDown(env.dispose);

      final taskId = await env.createTask();
      final controller = env.container.read(timerControllerProvider.notifier);

      await controller.start(taskId: taskId);
      controller.reset(taskId);

      final state = env.container.read(timerControllerProvider);

      expect(state.sessionForTask(taskId), isNull);
      expect(state.hasRunningSession, isFalse);
    });

    test('start persists the active timer with its session ID', () async {
      final env = await createTimerTestEnvironment();
      addTearDown(env.dispose);

      final taskId = await env.createTask();
      final controller = env.container.read(timerControllerProvider.notifier);

      await controller.start(taskId: taskId);

      await Future<void>.delayed(Duration.zero);

      final sessionId = env.container
          .read(timerControllerProvider)
          .sessionForTask(taskId)!
          .sessionSyncId;

      final timers = await env.activeTimerRepository.getForUser('test-user');

      expect(timers, hasLength(1));
      expect(timers.first.taskId, taskId);
      expect(timers.first.userId, 'test-user');
      expect(timers.first.status, TimerStatus.running.name);
      expect(timers.first.sessionSyncId, sessionId);
    });

    test('restores persisted active timers with their session ID', () async {
      final env = await createTimerTestEnvironment();
      addTearDown(env.dispose);

      const persistedSessionId = 'persisted-session-001';

      final persistedSession = TimerSessionState(
        status: TimerStatus.paused,
        startedAt: DateTime.now().subtract(const Duration(minutes: 5)),
        taskId: 1,
        accumulatedSeconds: 120,
        sessionSyncId: persistedSessionId,
      );

      await env.activeTimerRepository.save(
        userId: 'test-user',
        session: persistedSession,
      );

      env.container.read(timerControllerProvider);
      await Future<void>.delayed(Duration.zero);

      final session = env.container
          .read(timerControllerProvider)
          .sessionForTask(1);

      expect(session, isNotNull);
      expect(session!.status, TimerStatus.paused);
      expect(session.taskId, 1);
      expect(session.accumulatedSeconds, 120);
      expect(session.currentElapsedSeconds, 0);
      expect(session.sessionSyncId, persistedSessionId);
    });

    test('restores a running timer with derived elapsed time and ID', () async {
      final env = await createTimerTestEnvironment();
      addTearDown(env.dispose);

      const persistedSessionId = 'persisted-session-002';
      final startedAt = DateTime.now().subtract(const Duration(seconds: 5));

      await env.activeTimerRepository.save(
        userId: 'test-user',
        session: TimerSessionState(
          status: TimerStatus.running,
          startedAt: startedAt,
          currentSegmentStartedAt: startedAt,
          taskId: 1,
          accumulatedSeconds: 30,
          sessionSyncId: persistedSessionId,
        ),
      );

      env.container.read(timerControllerProvider);
      await Future<void>.delayed(Duration.zero);

      final session = env.container
          .read(timerControllerProvider)
          .sessionForTask(1);

      expect(session, isNotNull);
      expect(session!.status, TimerStatus.running);
      expect(session.taskId, 1);
      expect(session.accumulatedSeconds, 30);
      expect(session.currentElapsedSeconds, greaterThanOrEqualTo(5));
      expect(session.totalElapsedSeconds, greaterThanOrEqualTo(35));
      expect(session.sessionSyncId, persistedSessionId);
    });

    test(
      'stop creates a time entry using the session ID and removes timer',
      () async {
        final env = await createTimerTestEnvironment();
        addTearDown(env.dispose);

        final taskId = await env.createTask();
        final controller = env.container.read(timerControllerProvider.notifier);

        await controller.start(taskId: taskId);

        final sessionId = env.container
            .read(timerControllerProvider)
            .sessionForTask(taskId)!
            .sessionSyncId;

        await Future<void>.delayed(const Duration(seconds: 1));
        await controller.stop(taskId);

        final state = env.container.read(timerControllerProvider);

        expect(state.sessionForTask(taskId), isNull);

        final activeTimers = await env.activeTimerRepository.getForUser(
          'test-user',
        );
        expect(activeTimers, isEmpty);

        final entries = await env.timeEntryRepository.getEntriesForUser(
          'test-user',
        );

        expect(entries, hasLength(1));
        expect(entries.first.taskId, taskId);
        expect(entries.first.syncId, sessionId);
        expect(entries.first.durationSeconds, greaterThanOrEqualTo(1));
        expect(entries.first.endedAt, isNotNull);
      },
    );

    test('pause and resume preserve accumulated time when stopped', () async {
      final env = await createTimerTestEnvironment();
      addTearDown(env.dispose);

      final taskId = await env.createTask();
      final controller = env.container.read(timerControllerProvider.notifier);

      await controller.start(taskId: taskId);
      await Future<void>.delayed(const Duration(seconds: 1));

      controller.pause(taskId);

      final pausedSession = env.container
          .read(timerControllerProvider)
          .sessionForTask(taskId);

      expect(pausedSession, isNotNull);
      expect(pausedSession!.status, TimerStatus.paused);
      expect(pausedSession.accumulatedSeconds, greaterThanOrEqualTo(1));
      expect(pausedSession.currentElapsedSeconds, 0);

      final accumulatedAfterPause = pausedSession.accumulatedSeconds;
      final sessionId = pausedSession.sessionSyncId;

      await controller.resume(taskId);
      await Future<void>.delayed(const Duration(seconds: 1));

      final resumedSession = env.container
          .read(timerControllerProvider)
          .sessionForTask(taskId);

      expect(resumedSession, isNotNull);
      expect(resumedSession!.sessionSyncId, sessionId);

      await controller.stop(taskId);

      final entries = await env.timeEntryRepository.getEntriesForUser(
        'test-user',
      );

      expect(entries, hasLength(1));
      expect(entries.first.syncId, sessionId);
      expect(
        entries.first.durationSeconds!,
        greaterThanOrEqualTo(accumulatedAfterPause + 1),
      );
    });

    test('stop paused timer creates entry using accumulated time', () async {
      final env = await createTimerTestEnvironment();
      addTearDown(env.dispose);

      final taskId = await env.createTask();
      final controller = env.container.read(timerControllerProvider.notifier);

      await controller.start(taskId: taskId);
      await Future<void>.delayed(const Duration(seconds: 1));

      controller.pause(taskId);

      final pausedSession = env.container
          .read(timerControllerProvider)
          .sessionForTask(taskId);

      expect(pausedSession, isNotNull);
      expect(pausedSession!.status, TimerStatus.paused);
      expect(pausedSession.accumulatedSeconds, greaterThanOrEqualTo(1));

      final accumulatedSeconds = pausedSession.accumulatedSeconds;
      final sessionId = pausedSession.sessionSyncId;

      await controller.stop(taskId);

      final entries = await env.timeEntryRepository.getEntriesForUser(
        'test-user',
      );

      expect(entries, hasLength(1));
      expect(entries.first.taskId, taskId);
      expect(entries.first.syncId, sessionId);
      expect(entries.first.durationSeconds, accumulatedSeconds);

      final activeTimers = await env.activeTimerRepository.getForUser(
        'test-user',
      );
      expect(activeTimers, isEmpty);

      expect(
        env.container.read(timerControllerProvider).sessionForTask(taskId),
        isNull,
      );
    });

    test(
      'reset paused timer removes persisted timer without creating entry',
      () async {
        final env = await createTimerTestEnvironment();
        addTearDown(env.dispose);

        final taskId = await env.createTask();
        final controller = env.container.read(timerControllerProvider.notifier);

        await controller.start(taskId: taskId);
        await Future<void>.delayed(const Duration(seconds: 1));

        controller.pause(taskId);

        final pausedSession = env.container
            .read(timerControllerProvider)
            .sessionForTask(taskId);

        expect(pausedSession, isNotNull);
        expect(pausedSession!.status, TimerStatus.paused);

        final persistedBeforeReset = await env.activeTimerRepository.getForTask(
          userId: 'test-user',
          taskId: taskId,
        );

        expect(persistedBeforeReset, isNotNull);
        expect(
          persistedBeforeReset!.sessionSyncId,
          pausedSession.sessionSyncId,
        );

        await controller.reset(taskId);

        final state = env.container.read(timerControllerProvider);
        expect(state.sessionForTask(taskId), isNull);

        final persistedAfterReset = await env.activeTimerRepository.getForTask(
          userId: 'test-user',
          taskId: taskId,
        );

        expect(persistedAfterReset, isNull);

        final entries = await env.timeEntryRepository.getEntriesForUser(
          'test-user',
        );

        expect(entries, isEmpty);
      },
    );

    test('reset paused timer deletes its saved segments', () async {
      final env = await createTimerTestEnvironment();
      addTearDown(env.dispose);

      final taskId = await env.createTask();
      final controller = env.container.read(timerControllerProvider.notifier);

      // Start and pause to persist a segment.
      await controller.start(taskId: taskId);
      await Future<void>.delayed(const Duration(seconds: 1));

      await controller.pause(taskId);

      final pausedSession = env.container
          .read(timerControllerProvider)
          .sessionForTask(taskId);

      expect(pausedSession, isNotNull);
      expect(pausedSession!.status, TimerStatus.paused);

      final sessionSyncId = pausedSession.sessionSyncId;

      // Verify that pausing actually saved a segment.
      final segmentsBeforeReset = await env.database
          .select(env.database.timeEntrySegments)
          .get();

      final sessionSegmentsBeforeReset = segmentsBeforeReset
          .where(
            (segment) =>
                segment.userId == 'test-user' &&
                segment.sessionSyncId == sessionSyncId,
          )
          .toList();

      expect(sessionSegmentsBeforeReset, isNotEmpty);

      // Discard the paused session.
      await controller.reset(taskId);

      // The active session should be gone.
      final state = env.container.read(timerControllerProvider);
      expect(state.sessionForTask(taskId), isNull);

      // The persisted active timer should be gone.
      final persistedTimer = await env.activeTimerRepository.getForTask(
        userId: 'test-user',
        taskId: taskId,
      );

      expect(persistedTimer, isNull);

      // All segments belonging to the discarded session should be gone.
      final segmentsAfterReset = await env.database
          .select(env.database.timeEntrySegments)
          .get();

      final sessionSegmentsAfterReset = segmentsAfterReset
          .where((segment) => segment.sessionSyncId == sessionSyncId)
          .toList();

      expect(sessionSegmentsAfterReset, isEmpty);

      // Discarding must not create a completed time entry.
      final entries = await env.timeEntryRepository.getEntriesForUser(
        'test-user',
      );

      expect(entries, isEmpty);
    });

    test(
      'reset running timer deletes its saved segments and stops tracking',
      () async {
        final env = await createTimerTestEnvironment();
        addTearDown(env.dispose);

        final taskId = await env.createTask();
        final controller = env.container.read(timerControllerProvider.notifier);

        await controller.start(taskId: taskId);

        final sessionSyncId = env.container
            .read(timerControllerProvider)
            .sessionForTask(taskId)!
            .sessionSyncId;

        // Discard while running.
        await controller.reset(taskId);

        final state = env.container.read(timerControllerProvider);

        expect(state.sessionForTask(taskId), isNull);
        expect(state.runningSession, isNull);

        final persistedTimer = await env.activeTimerRepository.getForTask(
          userId: 'test-user',
          taskId: taskId,
        );

        expect(persistedTimer, isNull);

        final segments = await env.database
            .select(env.database.timeEntrySegments)
            .get();

        expect(
          segments.where((segment) => segment.sessionSyncId == sessionSyncId),
          isEmpty,
        );

        final entries = await env.timeEntryRepository.getEntriesForUser(
          'test-user',
        );
        expect(entries, isEmpty);
      },
    );
  });
}
