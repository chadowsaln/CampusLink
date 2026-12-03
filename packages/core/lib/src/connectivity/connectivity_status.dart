/// Network reachability as reported by the platform.
enum ConnectivityStatus {
  online,
  offline;

  bool get isOnline => this == ConnectivityStatus.online;

  bool get isOffline => this == ConnectivityStatus.offline;

  static ConnectivityStatus fromResults(Iterable<Object?> results) {
    for (final result in results) {
      final name = result?.toString() ?? '';
      if (name != 'ConnectivityResult.none' && name.isNotEmpty) {
        return ConnectivityStatus.online;
      }
    }
    return ConnectivityStatus.offline;
  }
}
