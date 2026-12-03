/// High-level state rendered by `SyncStatusBadge`.
enum SyncStatus {
  /// All local changes are pushed and the pull cursor is current.
  synced,

  /// A push/pull cycle is currently running.
  syncing,

  /// No network interface available; mutations are queued locally.
  offline,

  /// The last sync failed for a non-connectivity reason (auth, server, disk).
  error;

  bool get isBusy => this == SyncStatus.syncing;

  bool get isHealthy => this == SyncStatus.synced;

  bool get needsAttention => this == SyncStatus.error;
}
