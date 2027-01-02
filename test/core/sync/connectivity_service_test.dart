import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_tracker/core/sync/connectivity_service.dart';

void main() {
  group('ConnectivityService', () {
    late StreamController<List<ConnectivityResult>> controller;
    late ConnectivityService service;

    setUp(() {
      controller = StreamController<List<ConnectivityResult>>.broadcast();

      service = ConnectivityService(connectivityChanges: controller.stream);
    });

    tearDown(() async {
      await controller.close();
    });

    test('exposes the injected connectivity stream', () async {
      final expected = <ConnectivityResult>[ConnectivityResult.wifi];

      final event = expectLater(service.onConnectivityChanged, emits(expected));

      controller.add(expected);

      await event;
    });

    test('emits offline connectivity changes', () async {
      final expected = <ConnectivityResult>[ConnectivityResult.none];

      final event = expectLater(service.onConnectivityChanged, emits(expected));

      controller.add(expected);

      await event;
    });

    test('emits multiple connectivity changes in order', () async {
      final events = expectLater(
        service.onConnectivityChanged,
        emitsInOrder([
          [ConnectivityResult.none],
          [ConnectivityResult.mobile],
          [ConnectivityResult.wifi],
        ]),
      );

      controller.add([ConnectivityResult.none]);
      controller.add([ConnectivityResult.mobile]);
      controller.add([ConnectivityResult.wifi]);

      await events;
    });
  });
}
