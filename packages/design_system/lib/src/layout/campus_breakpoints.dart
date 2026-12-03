/// Responsive breakpoints shared by every CampusLink screen.
abstract final class CampusBreakpoints {
  /// Phones: bottom `NavigationBar`.
  static const double mobile = 600;

  /// Tablets: compact `NavigationRail`, single-pane content.
  static const double tablet = 1024;

  /// Desktop/web: extended rail + multi-pane content.
  static const double desktop = 1440;

  static CampusWindowSize windowSizeFor(double width) {
    if (width < mobile) {
      return CampusWindowSize.mobile;
    }
    if (width < tablet) {
      return CampusWindowSize.tablet;
    }
    return CampusWindowSize.desktop;
  }
}

enum CampusWindowSize { mobile, tablet, desktop }
