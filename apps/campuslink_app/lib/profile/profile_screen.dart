import 'package:campuslink_academic/campuslink_academic.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../auth/auth_controller.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final student = ref.watch(academicStudentProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            CampusCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    student?.fullName.isNotEmpty == true
                        ? student!.fullName
                        : (auth.user?.email ?? ''),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(auth.user?.email ?? ''),
                  const SizedBox(height: 4),
                  Text('Plan: ${student?.planTier ?? 'free'}'),
                  if (student?.universityId != null) ...<Widget>[
                    const SizedBox(height: 4),
                    Text('University: ${student!.universityId}'),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            CampusButton(
              label: 'My schedule',
              variant: CampusButtonVariant.outline,
              onPressed: () => context.push('/schedule'),
            ),
            const SizedBox(height: 8),
            CampusButton(
              label: 'Assignments',
              variant: CampusButtonVariant.outline,
              onPressed: () => context.push('/assignments'),
            ),
            const SizedBox(height: 8),
            CampusButton(
              label: 'Exams',
              variant: CampusButtonVariant.outline,
              onPressed: () => context.push('/exams'),
            ),
            const SizedBox(height: 8),
            CampusButton(
              label: 'Courses',
              variant: CampusButtonVariant.outline,
              onPressed: () => context.push('/courses'),
            ),
            const SizedBox(height: 16),
            CampusButton(
              label: 'Sign out',
              variant: CampusButtonVariant.outline,
              onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
            ),
          ],
        ),
      ),
    );
  }
}
