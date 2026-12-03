import 'package:campuslink_design_system/src/layout/campus_breakpoints.dart';
import 'package:flutter/material.dart';

/// A single destination rendered by [ResponsiveScaffold].
@immutable
class CampusDestination {
  const CampusDestination({
    required this.icon,
    required this.label,
    this.selectedIcon,
    this.tooltip,
  });

  final IconData icon;
  final IconData? selectedIcon;
  final String label;
  final String? tooltip;
}

/// Adaptive app shell.
///
/// * `< 600px` — Material 3 [NavigationBar] pinned to the bottom.
/// * `>= 600px` — [NavigationRail] on the start edge (right in RTL), extended
///   automatically at `>= 1024px`.
///
/// The widget only renders chrome; routing is owned by `apps/campuslink_app`
/// (GoRouter) so this package stays independent from feature packages.
class ResponsiveScaffold extends StatelessWidget {
  const ResponsiveScaffold({
    required this.body,
    this.destinations = const <CampusDestination>[],
    this.selectedIndex = 0,
    this.onDestinationSelected,
    this.title,
    this.actions = const <Widget>[],
    this.leading,
    this.floatingActionButton,
    this.drawer,
    this.extendRail = true,
    this.appBar,
    this.bottomBar,
    super.key,
  });

  final Widget body;
  final List<CampusDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int>? onDestinationSelected;
  final String? title;
  final List<Widget> actions;
  final Widget? leading;
  final Widget? floatingActionButton;
  final Widget? drawer;

  /// Whether the rail should expand to show labels on wide screens.
  final bool extendRail;

  /// Optional custom app bar. When provided, [title]/[actions]/[leading] are
  /// ignored.
  final PreferredSizeWidget? appBar;

  /// Optional persistent bar rendered under the body (e.g. a player).
  final Widget? bottomBar;

  static const Key mobileNavigationKey = ValueKey<String>('campus-mobile-nav');
  static const Key wideNavigationKey = ValueKey<String>('campus-wide-nav');

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = CampusBreakpoints.windowSizeFor(constraints.maxWidth);
        final isMobile = size == CampusWindowSize.mobile;
        final effectiveIndex = destinations.isEmpty
            ? 0
            : selectedIndex.clamp(0, destinations.length - 1);

        if (isMobile) {
          return Scaffold(
            key: const ValueKey<String>('campus-mobile-scaffold'),
            appBar: appBar ?? _buildAppBar(context),
            drawer: drawer,
            body: body,
            floatingActionButton: floatingActionButton,
            bottomNavigationBar: destinations.isEmpty && bottomBar == null
                ? null
                : _buildBottomArea(effectiveIndex),
          );
        }

        final extended = extendRail && size == CampusWindowSize.desktop;
        return Scaffold(
          key: const ValueKey<String>('campus-wide-scaffold'),
          drawer: drawer,
          body: SafeArea(
            bottom: false,
            child: Row(
              children: <Widget>[
                if (destinations.isNotEmpty) ...<Widget>[
                  NavigationRail(
                    key: wideNavigationKey,
                    extended: extended,
                    selectedIndex: effectiveIndex,
                    onDestinationSelected: onDestinationSelected,
                    labelType: extended
                        ? NavigationRailLabelType.none
                        : NavigationRailLabelType.all,
                    minWidth: 72,
                    minExtendedWidth: 240,
                    leading: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: leading,
                    ),
                    destinations: <NavigationRailDestination>[
                      for (final destination in destinations)
                        NavigationRailDestination(
                          icon: Icon(destination.icon),
                          selectedIcon: Icon(
                            destination.selectedIcon ?? destination.icon,
                          ),
                          label: Text(destination.label),
                        ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                ],
                Expanded(
                  child: Scaffold(
                    appBar: appBar ?? _buildAppBar(context),
                    body: body,
                    floatingActionButton: floatingActionButton,
                    bottomNavigationBar: bottomBar,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  PreferredSizeWidget? _buildAppBar(BuildContext context) {
    if (title == null && actions.isEmpty && leading == null) {
      return null;
    }
    return AppBar(
      title: title == null ? null : Text(title!),
      actions: actions,
      leading: leading,
    );
  }

  Widget? _buildBottomArea(int effectiveIndex) {
    if (destinations.isEmpty) {
      return bottomBar;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ?bottomBar,
        NavigationBar(
          key: mobileNavigationKey,
          selectedIndex: effectiveIndex,
          onDestinationSelected: onDestinationSelected,
          destinations: <NavigationDestination>[
            for (final destination in destinations)
              NavigationDestination(
                icon: Icon(destination.icon),
                selectedIcon: Icon(
                  destination.selectedIcon ?? destination.icon,
                ),
                label: destination.label,
                tooltip: destination.tooltip,
              ),
          ],
        ),
      ],
    );
  }
}
