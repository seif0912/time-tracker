import 'package:connectivity_plus/connectivity_plus.dart';

class ConnectivityService {
  ConnectivityService({Connectivity? connectivity, this._connectivityChanges})
    : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;
  final Stream<List<ConnectivityResult>>? _connectivityChanges;

  Stream<List<ConnectivityResult>> get onConnectivityChanged {
    return _connectivityChanges ?? _connectivity.onConnectivityChanged;
  }

  Future<bool> get isOnline async {
    final results = await _connectivity.checkConnectivity();

    return results.any((result) => result != ConnectivityResult.none);
  }
}
