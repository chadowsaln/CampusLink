import 'package:meta/meta.dart';

enum ResourceSortOrder { newest, highestRated, mostDownloaded }

/// Query criteria for browsing and searching university-scoped resources.
@immutable
class ResourceFilter {
  const ResourceFilter({
    this.query = '',
    this.categoryId,
    this.facultyId,
    this.courseId,
    this.sortOrder = ResourceSortOrder.newest,
  });

  final String query;
  final String? categoryId;
  final String? facultyId;
  final String? courseId;
  final ResourceSortOrder sortOrder;

  bool get hasActiveFilters =>
      query.trim().isNotEmpty ||
      categoryId != null ||
      facultyId != null ||
      courseId != null;

  ResourceFilter copyWith({
    String? query,
    String? categoryId,
    bool clearCategory = false,
    String? facultyId,
    bool clearFaculty = false,
    String? courseId,
    bool clearCourse = false,
    ResourceSortOrder? sortOrder,
  }) {
    return ResourceFilter(
      query: query ?? this.query,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      facultyId: clearFaculty ? null : (facultyId ?? this.facultyId),
      courseId: clearCourse ? null : (courseId ?? this.courseId),
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ResourceFilter &&
          runtimeType == other.runtimeType &&
          query == other.query &&
          categoryId == other.categoryId &&
          facultyId == other.facultyId &&
          courseId == other.courseId &&
          sortOrder == other.sortOrder;

  @override
  int get hashCode =>
      Object.hash(query, categoryId, facultyId, courseId, sortOrder);
}
