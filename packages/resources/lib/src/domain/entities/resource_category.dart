import 'package:meta/meta.dart';

/// Category classifying study materials inside the Resource Hub.
@immutable
class ResourceCategory {
  const ResourceCategory({
    required this.id,
    required this.name,
    required this.nameAr,
    required this.slug,
    this.icon = 'description',
    this.sortOrder = 0,
  });

  final String id;
  final String name;
  final String nameAr;
  final String slug;
  final String icon;
  final int sortOrder;

  String localizedName(String languageCode) =>
      languageCode == 'ar' ? nameAr : name;

  factory ResourceCategory.fromJson(Map<String, Object?> json) {
    return ResourceCategory(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      nameAr: (json['name_ar'] as String?) ?? (json['name'] as String?) ?? '',
      slug: (json['slug'] as String?) ?? '',
      icon: (json['icon'] as String?) ?? 'description',
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'name_ar': nameAr,
    'slug': slug,
    'icon': icon,
    'sort_order': sortOrder,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ResourceCategory &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          slug == other.slug;

  @override
  int get hashCode => Object.hash(id, slug);
}
