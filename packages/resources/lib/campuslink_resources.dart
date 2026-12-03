/// CampusLink Resource Hub package public API (`packages/resources`).
///
/// Exports GoRouter routes, responsive RTL/LTR screens, domain entities,
/// repository interfaces, Firebase/in-memory datasources, and Riverpod providers.
library;

export 'src/data/datasources/local_resource_cache_datasource.dart';
export 'src/data/datasources/offline_file_cache.dart';
export 'src/data/datasources/resource_remote_datasource.dart';
export 'src/data/repositories/resource_repository_impl.dart';
export 'src/domain/entities/downloaded_resource.dart';
export 'src/domain/entities/resource_category.dart';
export 'src/domain/entities/resource_filter.dart';
export 'src/domain/entities/resource_item.dart';
export 'src/domain/entities/resource_rating.dart';
export 'src/domain/repositories/resource_repository.dart';
export 'src/presentation/providers/resource_providers.dart';
export 'src/presentation/resources_routes.dart';
export 'src/presentation/screens/offline_library_screen.dart';
export 'src/presentation/screens/resource_detail_screen.dart';
export 'src/presentation/screens/resource_hub_screen.dart';
export 'src/presentation/screens/upload_resource_sheet.dart';
