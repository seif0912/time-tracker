import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/sync/sync_controller.dart';
import '../../../core/sync/sync_providers.dart';
import '../data/active_timer_providers.dart';
import '../data/time_entry_providers.dart';
import '../domain/timer_state.dart';
import '../../authentication/data/current_user_id_provider.dart';
import '../../tasks/presentation/task_time_entries_provider.dart';
import '../../timer/presentation/time_summary_controller.dart';

import '../../tasks/data/task_providers.dart';
import 'package:uuid/uuid.dart';

final timerControllerProvider = NotifierProvider<TimerController, TimerState>(
  TimerController.new,
);

class TimerController extends Notifier<TimerState> {
  Timer? _ticker;

  // Ensures database writes happen in the order they were requested.
  Future<void> _persistenceQueue = Future<void>.value();

  Future<void> _enqueuePersistence(Future<void> Function() operation) {
    final operationFuture = _persistenceQueue.then((_) => operation());

    // Keep the queue usable if one operation fails.
    _persistenceQueue = operationFuture.catchError(
      (Object error, StackTrace stackTrace) {},
    );

    return operationFuture;
  }

  @override
  TimerState build() {
    ref.onDispose(() {
      _ticker?.cancel();
    });

    unawaited(_restoreActiveTimers());

    return const TimerState();
  }

  Future<void> _restoreActiveTimers() async {
    final userId = ref.read(currentUserIdProvider);

    if (userId == null) {
      return;
    }

    final repository = ref.read(activeTimerRepositoryProvider);

    final activeTimers = await repository.getForUser(userId);

    if (activeTimers.isEmpty) {
      return;
    }

    final sessions = <int, TimerSessionState>{
      for (final timer in activeTimers)
        timer.taskId: repository.toSession(timer),
    };

    state = state.copyWith(sessions: sessions);

    if (state.hasRunningSession) {
      _startTicker();
    }
  }

  Future<void> _persistSession(TimerSessionState session) {
    final userId = ref.read(currentUserIdProvider);

    if (userId == null) return Future<void>.value();

    final repository = ref.read(activeTimerRepositoryProvider);

    return _enqueuePersistence(() async {
      await repository.save(userId: userId, session: session);
    });
  }

  Future<void> _saveSegment({
    required int taskId,
    required String sessionSyncId,
    required DateTime startedAt,
    required DateTime endedAt,
    required int durationSeconds,
  }) {
    final userId = ref.read(currentUserIdProvider);

    if (userId == null || durationSeconds <= 0) {
      return Future<void>.value();
    }

    final repository = ref.read(timeEntryRepositoryProvider);

    return _enqueuePersistence(() async {
      await repository.createTimeEntrySegment(
        userId: userId,
        taskId: taskId,
        syncId: const Uuid().v4(),
        sessionSyncId: sessionSyncId,
        startedAt: startedAt,
        endedAt: endedAt,
        durationSeconds: durationSeconds,
      );
    });
  }

  Future<void> _deletePersistedSession(int taskId, {String? sessionSyncId}) {
    final userId = ref.read(currentUserIdProvider);

    if (userId == null) return Future<void>.value();

    final activeTimerRepository = ref.read(activeTimerRepositoryProvider);
    final timeEntryRepository = ref.read(timeEntryRepositoryProvider);

    return _enqueuePersistence(() async {
      await activeTimerRepository.deleteForTask(userId: userId, taskId: taskId);

      if (sessionSyncId != null) {
        await timeEntryRepository.deleteSegmentsForSession(
          userId: userId,
          sessionSyncId: sessionSyncId,
        );
      }
    });
  }

  Future<void> start({required int taskId}) async {
    // Verify that the task still exists and is active.
    final task = await ref.read(taskRepositoryProvider).getTaskById(taskId);

    if (task == null || task.archived || task.deletedAt != null) {
      return;
    }

    final existingSession = state.sessionForTask(taskId);

    if (existingSession != null &&
        existingSession.status == TimerStatus.running) {
      return;
    }

    if (state.sessions.isNotEmpty && !state.sessions.containsKey(taskId)) {
      return;
    }

    if (state.hasRunningSession) {
      return;
    }

    final now = DateTime.now();

    final session =
        existingSession ??
        TimerSessionState(
          sessionSyncId: ref.read(syncIdGeneratorProvider).generate(),
          status: TimerStatus.running,
          startedAt: now,
          currentSegmentStartedAt: now,
          taskId: taskId,
        );

    final updatedSession = session.copyWith(
      status: TimerStatus.running,
      currentSegmentStartedAt: now,
      currentElapsedSeconds: 0,
    );

    final sessions = Map<int, TimerSessionState>.from(state.sessions);
    sessions[taskId] = updatedSession;

    state = state.copyWith(sessions: sessions);

    unawaited(_persistSession(updatedSession));

    _startTicker();
  }

  void _startTicker() {
    _ticker?.cancel();

    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      final runningSession = state.runningSession;

      if (runningSession == null) {
        _ticker?.cancel();
        return;
      }

      final segmentStart = runningSession.currentSegmentStartedAt;

      if (segmentStart == null) {
        return;
      }

      final elapsed = DateTime.now().difference(segmentStart).inSeconds;

      final updatedSession = runningSession.copyWith(
        currentElapsedSeconds: elapsed,
      );

      final sessions = Map<int, TimerSessionState>.from(state.sessions);

      sessions[runningSession.taskId] = updatedSession;

      state = state.copyWith(sessions: sessions);
    });
  }

  Future<void> pause(int taskId) async {
    final session = state.sessionForTask(taskId);

    if (session == null || session.status != TimerStatus.running) {
      return;
    }

    final segmentStart = session.currentSegmentStartedAt;

    if (segmentStart == null) return;

    final now = DateTime.now();
    final segmentDuration = now.difference(segmentStart).inSeconds;

    _ticker?.cancel();

    final updatedSession = session.copyWith(
      status: TimerStatus.paused,
      accumulatedSeconds: session.accumulatedSeconds + segmentDuration,
      currentElapsedSeconds: 0,
      currentSegmentStartedAt: null,
    );

    final sessions = Map<int, TimerSessionState>.from(state.sessions);
    sessions[taskId] = updatedSession;

    state = state.copyWith(sessions: sessions);

    // Save the segment independently when the timer is paused.
    await _saveSegment(
      taskId: taskId,
      sessionSyncId: session.sessionSyncId,
      startedAt: segmentStart,
      endedAt: now,
      durationSeconds: segmentDuration,
    );

    await _persistSession(updatedSession);
  }

  Future<void> resume(int taskId) async {
    // Verify that the task still exists and is active.
    final task = await ref.read(taskRepositoryProvider).getTaskById(taskId);

    if (task == null || task.archived || task.deletedAt != null) {
      return;
    }

    final session = state.sessionForTask(taskId);

    if (session == null || session.status != TimerStatus.paused) {
      return;
    }

    if (state.hasRunningSession) {
      return;
    }

    if (state.sessions.keys.any((id) => id != taskId)) {
      return;
    }

    final now = DateTime.now();

    final updatedSession = session.copyWith(
      status: TimerStatus.running,
      currentSegmentStartedAt: now,
      currentElapsedSeconds: 0,
    );

    final sessions = Map<int, TimerSessionState>.from(state.sessions);
    sessions[taskId] = updatedSession;

    state = state.copyWith(sessions: sessions);

    unawaited(_persistSession(updatedSession));

    _startTicker();
  }

  Future<void> stop(int taskId) async {
    final session = state.sessionForTask(taskId);

    if (session == null) return;

    final now = DateTime.now();

    DateTime? finalSegmentStartedAt;
    var finalSegmentDuration = 0;

    if (session.status == TimerStatus.running &&
        session.currentSegmentStartedAt != null) {
      finalSegmentStartedAt = session.currentSegmentStartedAt;
      finalSegmentDuration = now
          .difference(session.currentSegmentStartedAt!)
          .inSeconds;
    }

    final totalSeconds = session.accumulatedSeconds + finalSegmentDuration;

    _ticker?.cancel();

    final userId = ref.read(currentUserIdProvider);

    if (totalSeconds <= 0) {
      _removeSession(taskId);

      if (userId != null) {
        await _deletePersistedSession(taskId);
      }

      return;
    }

    if (userId == null) return;

    final syncId = session.sessionSyncId;
    final repository = ref.read(timeEntryRepositoryProvider);

    await repository.completeTimeEntry(
      taskId: taskId,
      syncId: syncId,
      userId: userId,
      startedAt: session.startedAt,
      endedAt: now,
      durationSeconds: totalSeconds,
      segmentStartedAt: finalSegmentStartedAt,
      segmentDurationSeconds: finalSegmentDuration,
    );

    // Refresh the task list totals and the task detail history.
    ref.invalidate(taskTimeSummariesProvider);
    ref.invalidate(taskTimeEntriesProvider(taskId));
    ref.invalidate(recentlyTrackedTasksProvider);

    await _deletePersistedSession(taskId);

    _removeSession(taskId);

    try {
      unawaited(_syncInBackground());
    } catch (_) {
      // The entry remains pending locally and will sync
      // when connectivity returns.
    }

    if (state.runningSession != null) {
      _startTicker();
    }
  }

  Future<void> _syncInBackground() async {
    try {
      await ref.read(syncControllerProvider.notifier).sync();
    } catch (_) {
      // The entry remains pending locally for a later sync.
    }
  }

  void _removeSession(int taskId) {
    final sessions = Map<int, TimerSessionState>.from(state.sessions);

    sessions.remove(taskId);

    state = state.copyWith(sessions: sessions);
  }

  Future<void> reset(int taskId) async {
    final session = state.sessionForTask(taskId);

    if (session?.status == TimerStatus.running) {
      _ticker?.cancel();
    }

    // Remove it from the UI immediately.
    _removeSession(taskId);

    // Wait for any earlier saves, then delete the persisted timer
    // and all segments belonging to this session.
    await _deletePersistedSession(
      taskId,
      sessionSyncId: session?.sessionSyncId,
    );

    if (state.runningSession != null) {
      _startTicker();
    }
  }
}
