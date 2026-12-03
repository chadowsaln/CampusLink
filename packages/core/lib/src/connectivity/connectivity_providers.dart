import 'package:campuslink_core/src/connectivity/connectivity_status.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Injectable connectivity source so tests and desktop builds can override the
/// plugin without touching platform channels.
abstract interface class ConnectivityService {
  Future<ConnectivityStatus> check();

  Stream<ConnectivityStatus> get changes;
}

/// Default implementation backed by `connectivity_plus`.
class PlatformConnectivityService implements ConnectivityService {
  PlatformConnectivityService({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  @override
  Future<ConnectivityStatus> check() async {
    final results = await _connectivity.checkConnectivity();
    return ConnectivityStatus.fromResults(results);
  }

  @override
  Stream<ConnectivityStatus> get changes => _connectivity.onConnectivityChanged
      .map(ConnectivityStatus.fromResults)
      .distinct();
}

final Provider<ConnectivityService> connectivityServiceProvider =
    Provider<ConnectivityService>((ref) => PlatformConnectivityService());

/// Live connectivity stream. Emits the current status immediately, then every
/// platform change. Tracks 04/05/06 watch this to show offline banners and to
/// decide whether to trigger an Outbox sync run.
final StreamProvider<ConnectivityStatus> connectivityStatusProvider =
    StreamProvider<ConnectivityStatus>((ref) async* {
      final service = ref.watch(connectivityServiceProvider);
      yield await service.check();
      yield* service.changes;
    }, name: 'connectivityStatusProvider');
