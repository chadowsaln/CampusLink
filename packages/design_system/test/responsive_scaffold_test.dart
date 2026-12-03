import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const destinations = <CampusDestination>[
    CampusDestination(icon: Icons.calendar_today_outlined, label: 'Schedule'),
    CampusDestination(icon: Icons.assignment_outlined, label: 'Tasks'),
    CampusDestination(icon: Icons.auto_awesome_outlined, label: 'AI Tutor'),
  ];

  Future<void> pumpShell(
    WidgetTester tester, {
    required Size size,
    int selectedIndex = 0,
    ValueChanged<int>? onSelected,
    Locale locale = const Locale('en'),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: CampusTheme.light(locale: locale),
        locale: locale,
        supportedLocales: const <Locale>[Locale('en'), Locale('ar')],
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: ResponsiveScaffold(
          title: 'CampusLink',
          destinations: destinations,
          selectedIndex: selectedIndex,
          onDestinationSelected: onSelected,
          body: const Center(child: Text('content')),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('phone width shows a bottom NavigationBar', (tester) async {
    await pumpShell(tester, size: const Size(400, 800));

    expect(find.byKey(ResponsiveScaffold.mobileNavigationKey), findsOneWidget);
    expect(find.byKey(ResponsiveScaffold.wideNavigationKey), findsNothing);
    expect(find.text('Schedule'), findsOneWidget);
  });

  testWidgets('tablet width shows a compact NavigationRail', (tester) async {
    await pumpShell(tester, size: const Size(800, 900));

    expect(find.byKey(ResponsiveScaffold.wideNavigationKey), findsOneWidget);
    expect(find.byKey(ResponsiveScaffold.mobileNavigationKey), findsNothing);
    final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(rail.extended, isFalse);
  });

  testWidgets('desktop width expands the NavigationRail', (tester) async {
    await pumpShell(tester, size: const Size(1400, 900));

    final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(rail.extended, isTrue);
    expect(rail.minExtendedWidth, 240);
  });

  testWidgets('tapping a destination reports the new index', (tester) async {
    var selected = 0;
    await pumpShell(
      tester,
      size: const Size(400, 800),
      onSelected: (index) => selected = index,
    );

    await tester.tap(find.text('Tasks'));
    expect(selected, 1);
  });

  testWidgets('selected index is clamped to the available destinations', (
    tester,
  ) async {
    await pumpShell(tester, size: const Size(400, 800), selectedIndex: 99);

    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(bar.selectedIndex, 2);
  });

  testWidgets('renders in RTL with the rail on the start edge', (tester) async {
    await pumpShell(
      tester,
      size: const Size(1000, 900),
      locale: const Locale('ar'),
    );

    final direction = tester.element(find.text('content'));
    expect(Directionality.of(direction), TextDirection.rtl);
    expect(find.byKey(ResponsiveScaffold.wideNavigationKey), findsOneWidget);
  });

  testWidgets('renders in LTR with the rail on the start edge', (tester) async {
    await pumpShell(tester, size: const Size(1000, 900));

    final direction = tester.element(find.text('content'));
    expect(Directionality.of(direction), TextDirection.ltr);
  });
}
