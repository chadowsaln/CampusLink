import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CampusTheme', () {
    test('dark theme uses Dark Navy surfaces and brand accents', () {
      final theme = CampusTheme.dark();
      expect(theme.brightness, Brightness.dark);
      expect(theme.colorScheme.primary, CampusColors.electricPurple);
      expect(theme.colorScheme.secondary, CampusColors.royalBlue);
      expect(theme.scaffoldBackgroundColor, CampusColors.navy900);
      expect(theme.useMaterial3, isTrue);
    });

    test('light theme uses a light surface with the same accents', () {
      final theme = CampusTheme.light();
      expect(theme.brightness, Brightness.light);
      expect(theme.colorScheme.primary, CampusColors.electricPurple);
      expect(theme.colorScheme.surface, CampusColors.white);
      expect(theme.scaffoldBackgroundColor, CampusColors.cloud);
    });

    test('English typography uses Inter and Arabic uses Cairo', () {
      final english = CampusTheme.light(locale: const Locale('en'));
      final arabic = CampusTheme.light(locale: const Locale('ar'));

      expect(
        english.textTheme.bodyMedium?.fontFamily,
        CampusTypography.englishFontFamily,
      );
      expect(
        arabic.textTheme.bodyMedium?.fontFamily,
        CampusTypography.arabicFontFamily,
      );
      expect(CampusTheme.isArabic(const Locale('ar')), isTrue);
      expect(CampusTheme.isArabic(const Locale('en')), isFalse);
    });

    test('breakpoints map phone, tablet and desktop widths', () {
      expect(CampusBreakpoints.windowSizeFor(599), CampusWindowSize.mobile);
      expect(CampusBreakpoints.windowSizeFor(600), CampusWindowSize.tablet);
      expect(CampusBreakpoints.windowSizeFor(1023), CampusWindowSize.tablet);
      expect(CampusBreakpoints.windowSizeFor(1024), CampusWindowSize.desktop);
    });
  });

  group('CampusCard', () {
    testWidgets('renders content and handles taps', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _harness(
          CampusCard(onTap: () => taps++, child: const Text('Weekly schedule')),
        ),
      );

      expect(find.text('Weekly schedule'), findsOneWidget);
      await tester.tap(find.byType(CampusCard));
      expect(taps, 1);
    });
  });

  group('CampusButton', () {
    testWidgets('shows a spinner and disables taps while loading', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _harness(
          CampusButton(
            label: 'Generate quiz',
            isLoading: true,
            onPressed: () => taps++,
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Generate quiz'), findsOneWidget);
      await tester.tap(find.byType(CampusButton));
      expect(taps, 0);
    });

    testWidgets('fires onPressed when idle', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _harness(CampusButton(label: 'Save', onPressed: () => taps++)),
      );
      await tester.tap(find.text('Save'));
      expect(taps, 1);
    });
  });

  group('CampusTextField', () {
    testWidgets('runs validators', (tester) async {
      final formKey = GlobalKey<FormState>();
      await tester.pumpWidget(
        _harness(
          Form(
            key: formKey,
            child: CampusTextField(
              label: 'Course code',
              validator: (value) =>
                  (value == null || value.isEmpty) ? 'Required' : null,
            ),
          ),
        ),
      );

      expect(formKey.currentState!.validate(), isFalse);
      await tester.pump();
      expect(find.text('Required'), findsOneWidget);
    });
  });

  group('CampusEmptyState', () {
    testWidgets('renders title, message and action', (tester) async {
      await tester.pumpWidget(
        _harness(
          const CampusEmptyState(
            title: 'No assignments yet',
            message: 'Add your first assignment to get started.',
            action: Text('Add'),
          ),
        ),
      );

      expect(find.text('No assignments yet'), findsOneWidget);
      expect(
        find.text('Add your first assignment to get started.'),
        findsOneWidget,
      );
      expect(find.text('Add'), findsOneWidget);
    });
  });

  group('CampusLoadingSkeleton', () {
    testWidgets('animates by default and is static with reduced motion', (
      tester,
    ) async {
      await tester.pumpWidget(
        _harness(const CampusLoadingSkeleton(height: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _harness(
          const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: CampusLoadingSkeleton(height: 20),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });

  group('SyncStatusBadge', () {
    testWidgets('renders every status label', (tester) async {
      for (final status in SyncStatus.values) {
        await tester.pumpWidget(_harness(SyncStatusBadge(status: status)));
        await tester.pump();
        expect(
          find.text(SyncStatusBadge.defaultLabels[status]!),
          findsOneWidget,
          reason: 'label for $status',
        );
      }
    });

    testWidgets('shows the pending count and supports custom labels', (
      tester,
    ) async {
      await tester.pumpWidget(
        _harness(
          const SyncStatusBadge(
            status: SyncStatus.offline,
            pendingCount: 3,
            labels: <SyncStatus, String>{SyncStatus.offline: 'دون اتصال'},
          ),
        ),
      );
      expect(find.text('دون اتصال · 3'), findsOneWidget);
    });
  });
}

Widget _harness(Widget child) {
  return MaterialApp(
    theme: CampusTheme.light(),
    darkTheme: CampusTheme.dark(),
    home: Scaffold(body: Center(child: child)),
  );
}
