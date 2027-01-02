import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/authentication/data/auth_providers.dart';
import '../../features/tasks/data/task_sync_providers.dart';
import '../../features/tasks/presentation/task_controller.dart';
import '../../features/dashboard/presentation/dashboard_controller.dart';
import '../../features/timer/data/time_entry_sync_providers.dart';
import '../logging/app_logger.dart';
import 'connectivity_provider.dart';

import '../../features/tasks/data/task_providers.dart';
import '../../features/timer/data/time_entry_providers.dart';
import '../../features/timer/presentation/time_summary_controller.dart';
import '../../features/home/presentation/providers/today_time_stats_provider.dart';

final syncControllerProvider = AsyncNotifierProvider<SyncController, void>(
  SyncController.new,
);

class SyncController extends AsyncNotifier<void> with WidgetsBindingObserver {
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  StreamSubscription<User?>? _authSubscription;

  bool _isSyncing = false;
  bool _syncRequested = false;

  @override
  Future<void> build() async {
    WidgetsBinding.instance.addObserver(this);

    ref.onDispose(() {
      WidgetsBinding.instance.removeObserver(this);
      _connectivitySubscription?.cancel();
      _authSubscription?.cancel();
    });

    final authRepository = ref.read(authRepositoryProvider);
    final initialAuthState = Completer<void>();

    // Listen for authentication changes.
    _authSubscription = authRepository.authStateChanges.listen(
      (user) {
        if (!initialAuthState.isCompleted) {
          // First event: Firebase has restored authentication state.
          // The initial sync is handled below.
          initialAuthState.complete();
        } else if (user != null) {
          // Subsequent sign-in event.
          unawaited(sync());
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!initialAuthState.isCompleted) {
          initialAuthState.completeError(error, stackTrace);
        }
      },
    );

    // Listen for connectivity changes.
    _connectivitySubscription = ref
        .read(connectivityServiceProvider)
        .onConnectivityChanged
        .listen(_handleConnectivityChange);

    // Wait for Firebase authentication restoration.
    await initialAuthState.future;

    // Perform initial synchronization once.
    await sync();
  }

  Future<void> _handleConnectivityChange(
    List<ConnectivityResult> results,
  ) async {
    final isOnline = results.any((result) => result != ConnectivityResult.none);

    if (!isOnline) return;

    await sync();
  }

  Future<void> sync() async {
    // Queue a request if another sync is already running.
    if (_isSyncing) {
      _syncRequested = true;
      return;
    }

    _isSyncing = true;

    try {
      do {
        _syncRequested = false;

        final user = ref.read(authRepositoryProvider).currentUser;

        if (user == null) {
          break;
        }

        // Synchronize remote tasks.
        await ref.read(taskSyncServiceProvider).syncTasks(user.uid);

        // Synchronize remote time entries.
        await ref.read(timeEntrySyncServiceProvider).syncTimeEntries(user.uid);

        // Refresh task-related providers.
        ref.invalidate(taskControllerProvider);
        ref.invalidate(userTasksProvider);

        // Refresh time-entry-related providers.
        ref.invalidate(recentlyTrackedTasksProvider);
        ref.invalidate(switchTaskRecentTasksProvider);
        ref.invalidate(todayTimeStatsProvider);
        ref.invalidate(taskTimeSummariesProvider);

        // Refresh dashboard data.
        ref.invalidate(dashboardControllerProvider);
      } while (_syncRequested);
    } catch (error, stackTrace) {
      AppLogger.error(
        'Synchronization failed',
        error: error,
        stackTrace: stackTrace,
      );
    } finally {
      _isSyncing = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(sync());
    }
  }
}
