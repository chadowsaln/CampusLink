import 'package:campuslink_academic/campuslink_academic.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../auth/auth_controller.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  String? _universityId;
  String? _facultyId;
  int? _academicYear;
  bool _saving = false;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final universitiesAsync = ref.watch(universitiesProvider);
    final facultiesAsync = _universityId == null
        ? const AsyncData<List<Faculty>>(<Faculty>[])
        : ref.watch(facultiesProvider(_universityId!));

    return Scaffold(
      appBar: AppBar(title: const Text('Set up your campus')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: <Widget>[
            CampusCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Choose your university',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    onChanged: (value) => setState(() => _query = value),
                    decoration: const InputDecoration(
                      hintText: 'Search universities…',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  switch (universitiesAsync) {
                    AsyncData(value: final universities) =>
                      _universityList(universities),
                    AsyncError() => const Text('Failed to load universities.'),
                    _ => const Padding(
                        padding: EdgeInsets.all(16),
                        child: CampusLoadingSkeleton(height: 48),
                      ),
                  },
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_universityId != null) ...<Widget>[
              CampusCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      'Faculty & year',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    switch (facultiesAsync) {
                      AsyncData(value: final faculties) =>
                        DropdownButtonFormField<String?>(
                          initialValue: _facultyId,
                          decoration:
                              const InputDecoration(labelText: 'Faculty'),
                          items: <DropdownMenuItem<String?>>[
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('Skip'),
                            ),
                            for (final faculty in faculties)
                              DropdownMenuItem<String?>(
                                value: faculty.id,
                                child: Text(faculty.name),
                              ),
                          ],
                          onChanged: (value) =>
                              setState(() => _facultyId = value),
                        ),
                      _ => const CampusLoadingSkeleton(height: 48),
                    },
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int?>(
                      initialValue: _academicYear,
                      decoration: const InputDecoration(labelText: 'Academic year'),
                      items: List<DropdownMenuItem<int?>>.generate(
                        6,
                        (index) => DropdownMenuItem<int?>(
                          value: index + 1,
                          child: Text('Year ${index + 1}'),
                        ),
                      ),
                      onChanged: (value) =>
                          setState(() => _academicYear = value),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              CampusButton(
                label: 'Continue',
                expands: true,
                isLoading: _saving,
                onPressed: _saving ? null : _finish,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _universityList(List<University> universities) {
    final filtered = universities.where((university) {
      if (_query.trim().isEmpty) {
        return true;
      }
      final q = _query.toLowerCase();
      return university.name.toLowerCase().contains(q) ||
          university.nameAr.contains(_query) ||
          university.slug.toLowerCase().contains(q);
    }).toList(growable: false);

    if (filtered.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Text('No universities found.'),
      );
    }

    return Column(
      children: <Widget>[
        for (final university in filtered.take(20))
          ListTile(
            title: Text(university.name),
            subtitle: Text(university.nameAr),
            trailing: _universityId == university.id
                ? const Icon(Icons.check_circle_rounded)
                : null,
            onTap: () => setState(() {
              _universityId = university.id;
              _facultyId = null;
            }),
          ),
      ],
    );
  }

  Future<void> _finish() async {
    if (_universityId == null) {
      return;
    }
    setState(() => _saving = true);

    final authState = ref.read(authControllerProvider);
    final user = authState.user;
    final email = user?.email ?? '';
    final university = ref
            .read(universitiesProvider)
            .valueOrNull
            ?.firstWhere(
              (item) => item.id == _universityId,
              orElse: () => University(
                id: _universityId!,
                name: '',
                nameAr: '',
                slug: '',
                institutionType: InstitutionType.university,
                countryCode: 'EG',
                allowedDomains: const <String>[],
              ),
            );
    final domain = email.split('@').last.toLowerCase();
    final verified =
        (university?.allowedDomains ?? const <String>[]).contains(domain) &&
        domain.isNotEmpty;

    await ref.read(authControllerProvider.notifier).saveOnboarding(
          universityId: _universityId!,
          facultyId: _facultyId,
          academicYear: _academicYear,
          preferredLocale: Localizations.localeOf(context).languageCode,
          isUniversityVerified: verified,
          verificationMethod: verified ? 'domain' : 'none',
        );

    if (mounted) {
      setState(() => _saving = false);
      context.go('/home');
    }
  }
}
