/// CampusLink offline-first storage public API.
///
/// Feature packages depend only on this barrel file:
/// ```dart
/// import 'package:campuslink_local_storage/campuslink_local_storage.dart';
/// ```
library;

export 'src/database/app_database.dart';
export 'src/database/tables.dart';
export 'src/sync/field_level_lww_resolver.dart';
export 'src/sync/outbox_sync_engine.dart';
export 'src/sync/sync_entity_adapters.dart';
export 'src/sync/sync_models.dart';
export 'src/sync/sync_providers.dart';
export 'src/sync/sync_transport.dart';
