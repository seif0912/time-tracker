import 'package:flutter_riverpod/flutter_riverpod.dart';

final selectedTaskIdProvider = NotifierProvider<SelectedTaskIdNotifier, int?>(
  SelectedTaskIdNotifier.new,
);

class SelectedTaskIdNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  void select(int? taskId) {
    state = taskId;
  }

  void toggle(int taskId) {
    state = state == taskId ? null : taskId;
  }
}
