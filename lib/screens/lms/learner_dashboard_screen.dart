import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/backend.dart';
import '../../data/brand_data.dart';
import '../../data/models.dart';
import '../../data/reporting.dart';
import '../../state/auth_controller.dart';
import '../../state/cart_provider.dart';
import '../../state/learning_providers.dart';
import '../../state/providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/portal_shell.dart';

class LearnerDashboardScreen extends ConsumerStatefulWidget {
  const LearnerDashboardScreen({super.key});

  @override
  ConsumerState<LearnerDashboardScreen> createState() =>
      _LearnerDashboardScreenState();
}

class _LearnerDashboardScreenState
    extends ConsumerState<LearnerDashboardScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _profileKey = GlobalKey<FormState>();
  String _preferredArea = 'Emotional Intelligence';
  bool _seededProfile = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  int _courseHours(Set<String> enrolledIds, List<Course> catalog) {
    final titles = [
      for (final id in enrolledIds)
        catalog
            .firstWhere((c) => c.id == id, orElse: () => catalog.first)
            .title,
    ];
    return Reporting.learningHoursFor(titles);
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(userProfileProvider).valueOrNull;
    if (!_seededProfile && profile != null) {
      _name.text = profile.displayName;
      _email.text = profile.email;
      _seededProfile = true;
    }

    final enrolment = ref.watch(enrolmentProvider);
    final ordersState = ref.watch(ordersProvider);
    final activeId = ref.watch(activeCourseIdProvider);
    final catalog =
        ref.watch(coursesProvider).valueOrNull?.dataOrNull ?? Content.courses;
    final active = catalog.firstWhere(
      (c) => c.id == activeId,
      orElse: () => catalog.first,
    );
    final progress = enrolment.progressOf(active.id);
    final pct = (progress * 100).round();
    final inProgressCount = enrolment.enrolled
        .where((id) => enrolment.progressOf(id) < 0.99)
        .length;

    return PortalShell(
      title: 'Learner Dashboard',
      subtitle: enrolment.demo
          ? 'Preview mode — connect Supabase for live progress'
          : 'Welcome back — pick up where you left off',
      activeRoute: '/dashboard',
      items: const [
        PortalNavItem('Overview', Icons.dashboard_rounded, '/dashboard'),
        PortalNavItem('Course player', Icons.play_circle_rounded, '/player'),
        PortalNavItem('Quiz / Assessment', Icons.quiz_rounded, '/quiz'),
        PortalNavItem(
            'Certificate', Icons.workspace_premium_rounded, '/certificate'),
        PortalNavItem('Learning Hub', Icons.school_rounded, '/upskilling'),
        PortalNavItem('Store', Icons.storefront_rounded, '/store'),
        PortalNavItem('My orders', Icons.receipt_long_rounded, '/orders'),
        PortalNavItem(
            'Digital library', Icons.download_rounded, '/digital-library'),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _continueCard(
            displayName: profile?.displayName ?? 'Learner',
            course: active,
            pct: pct,
          ),
          const SizedBox(height: 22),
          ResponsiveBuilder(
            builder: (context, type) {
              final tiles = [
                StatTile(
                    value: '${enrolment.enrolled.length}',
                    label: 'Courses enrolled',
                    icon: Icons.menu_book_rounded,
                    accent: AppColors.deepBlue),
                StatTile(
                    value: '$inProgressCount',
                    label: 'In progress',
                    icon: Icons.timelapse_rounded,
                    accent: AppColors.purple),
                StatTile(
                    value: '${enrolment.completedCoursesCount}',
                    label: 'Completed',
                    icon: Icons.workspace_premium_rounded,
                    accent: AppColors.softYellow),
                StatTile(
                    value: '${_courseHours(enrolment.enrolled, catalog)}h',
                    label: 'Learning hours',
                    icon: Icons.schedule_rounded,
                    accent: AppColors.teal),
              ];
              if (type == ScreenType.mobile) {
                return Column(
                  children: [
                    for (final t in tiles)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 14), child: t),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < tiles.length; i++) ...[
                    if (i > 0) const SizedBox(width: 16),
                    Expanded(child: tiles[i]),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 22),
          ResponsiveBuilder(
            builder: (context, type) {
              final learning = _myLearning(enrolment, catalog);
              final side = Column(
                children: [
                  _achievements(enrolment),
                  const SizedBox(height: 20),
                  _profileForm(),
                ],
              );
              if (type != ScreenType.desktop) {
                return Column(children: [
                  learning,
                  const SizedBox(height: 22),
                  side,
                ]);
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 7, child: learning),
                  const SizedBox(width: 22),
                  Expanded(flex: 5, child: side),
                ],
              );
            },
          ),
          const SizedBox(height: 22),
          _ordersPanel(ordersState.orders),
        ],
      ),
    );
  }

  Widget _continueCard({
    required String displayName,
    required Course course,
    required int pct,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.deepBlue, Color(0xFF2A2F63)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: ResponsiveBuilder(
        builder: (context, type) {
          final text = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Welcome, $displayName',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text('Continue learning — pick up where you left off.',
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: .8), fontSize: 15)),
              const SizedBox(height: 22),
              Tag(label: course.category, color: AppColors.softYellow),
              const SizedBox(height: 14),
              Text(course.title,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: pct / 100),
                        duration: 900.ms,
                        curve: Curves.easeOutCubic,
                        builder: (context, v, _) => LinearProgressIndicator(
                          value: v,
                          minHeight: 10,
                          backgroundColor: Colors.white.withValues(alpha: .2),
                          valueColor: const AlwaysStoppedAnimation(
                              AppColors.softYellow),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Text('$pct%',
                      style: const TextStyle(
                          color: AppColors.softYellow,
                          fontWeight: FontWeight.w800,
                          fontSize: 18)),
                ],
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 12,
                runSpacing: 10,
                children: [
                  PrimaryButton(
                    label: 'Continue Course',
                    icon: Icons.play_arrow_rounded,
                    onPressed: () {
                      ref
                          .read(activeCourseIdProvider.notifier)
                          .select(course.id);
                      Navigator.pushNamed(context, '/player');
                    },
                  ),
                  GhostButton(
                    label: 'Take the quiz',
                    compact: true,
                    onPressed: () =>
                        Navigator.pushNamed(context, '/quiz', arguments: course),
                  ),
                ],
              ),
            ],
          );

          final ring = SizedBox(
            width: 150,
            height: 150,
            child: Stack(
              fit: StackFit.expand,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: pct / 100),
                  duration: 1000.ms,
                  curve: Curves.easeOutCubic,
                  builder: (context, v, _) => CircularProgressIndicator(
                    value: v,
                    strokeWidth: 12,
                    backgroundColor: Colors.white.withValues(alpha: .18),
                    valueColor:
                        const AlwaysStoppedAnimation(AppColors.softYellow),
                  ),
                ),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('$pct%',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 30,
                              fontWeight: FontWeight.w800)),
                      Text('complete',
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: .7),
                              fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          ).animate().fadeIn(delay: 200.ms).scale(
              begin: const Offset(.9, .9),
              end: const Offset(1, 1),
              duration: 600.ms);

          if (type == ScreenType.mobile) {
            return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [text, const SizedBox(height: 26), Center(child: ring)]);
          }
          return Row(
            children: [
              Expanded(child: text),
              const SizedBox(width: 30),
              ring,
            ],
          );
        },
      ),
    );
  }

  Widget _myLearning(EnrolmentState enrolment, List<Course> catalog) {
    return Panel(
      title: 'My learning',
      trailing: TextButton(
        onPressed: () => Navigator.pushNamed(context, '/upskilling'),
        child: const Text('Browse more'),
      ),
      child: enrolment.enrolled.isEmpty
          ? EmptyState(
              icon: Icons.school_outlined,
              title: 'No courses enrolled yet',
              message: 'Explore the Learning Hub to enrol in a programme.',
              action: PrimaryButton(
                label: 'Browse courses',
                compact: true,
                onPressed: () => Navigator.pushNamed(context, '/upskilling'),
              ),
            )
          : Column(
              children: [
                for (final id in enrolment.enrolled)
                  Builder(builder: (context) {
                    final c = catalog.firstWhere((x) => x.id == id,
                        orElse: () => catalog.first);
                    final p = enrolment.progressOf(c.id);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.bg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          NetworkImg(
                            url: c.image,
                            width: 64,
                            height: 64,
                            radius: BorderRadius.circular(12),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(c.title,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15)),
                                const SizedBox(height: 4),
                                Text('${c.modules} modules · ${c.duration}',
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppColors.muted)),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(99),
                                        child: LinearProgressIndicator(
                                          value: p,
                                          minHeight: 7,
                                          backgroundColor: AppColors.border,
                                          valueColor:
                                              const AlwaysStoppedAnimation(
                                                  AppColors.purple),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Text('${(p * 100).round()}%',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13)),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          PrimaryButton(
                            label: p >= 1 ? 'Review' : 'Continue',
                            compact: true,
                            onPressed: () {
                              ref
                                  .read(activeCourseIdProvider.notifier)
                                  .select(c.id);
                              Navigator.pushNamed(context, '/player');
                            },
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
    );
  }

  Widget _achievements(EnrolmentState enrolment) {
    return Panel(
      title: 'Achievements',
      child: Column(
        children: [
          Row(
            children: [
              _badge(
                  Icons.workspace_premium_rounded,
                  AppColors.softYellow,
                  '${enrolment.completedCoursesCount}',
                  'Certificates'),
              const SizedBox(width: 12),
              _badge(
                  Icons.emoji_events_rounded,
                  AppColors.purple,
                  '${enrolment.totalCompletedLessons}',
                  'Lessons completed'),
              const SizedBox(width: 12),
              _badge(Icons.menu_book_rounded, AppColors.teal,
                  '${enrolment.enrolled.length}', 'Courses enrolled'),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.purpleSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_rounded, size: 18, color: AppColors.purple),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Complete all modules and pass the final assessment (4/5) to unlock your verifiable certificate.',
                    style: TextStyle(fontSize: 13, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _badge(IconData icon, Color c, String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Icon(icon, color: c, size: 24),
            const SizedBox(height: 8),
            Text(value,
                style: const TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 17)),
            Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
          ],
        ),
      ),
    );
  }

  Widget _profileForm() {
    return Panel(
      title: 'Profile',
      child: Form(
        key: _profileKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Full name',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Name is required' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _email,
              readOnly: true,
              decoration: const InputDecoration(
                labelText: 'Email',
                prefixIcon: Icon(Icons.mail_outline_rounded),
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _preferredArea,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Preferred learning area',
                prefixIcon: Icon(Icons.favorite_outline_rounded),
              ),
              items: const [
                DropdownMenuItem(
                    value: 'Emotional Intelligence',
                    child: Text('Emotional Intelligence')),
                DropdownMenuItem(
                    value: 'Leadership', child: Text('Leadership')),
                DropdownMenuItem(
                    value: 'Mindfulness', child: Text('Mindfulness')),
                DropdownMenuItem(
                    value: 'Communication', child: Text('Communication')),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _preferredArea = v);
              },
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                PrimaryButton(
                  label: 'Save changes',
                  compact: true,
                  onPressed: () async {
                    if (!_profileKey.currentState!.validate()) return;
                    if (!Backend.isConfigured) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text(
                                'Profile updates require a configured Supabase backend.')),
                      );
                      return;
                    }
                    final result = await ref
                        .read(authControllerProvider)
                        .updateDisplayName(_name.text.trim());
                    if (!mounted) return;
                    result.when(
                      success: (_) => ScaffoldMessenger.of(context)
                          .showSnackBar(
                              const SnackBar(content: Text('Profile updated'))),
                      failure: (f) => ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(f.message))),
                    );
                  },
                ),
                GhostButton(
                  label: 'Change password',
                  compact: true,
                  onPressed: () => _changePassword(context),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _changePassword(BuildContext context) {
    final formKey = GlobalKey<FormState>();
    final current = TextEditingController();
    final next = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Change password'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Your password is changed through the configured authentication service.',
                style: TextStyle(fontSize: 13, color: AppColors.muted),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: current,
                obscureText: true,
                decoration:
                    const InputDecoration(labelText: 'Current password *'),
                validator: (v) {
                  if (v == null || v.isEmpty) {
                    return 'Enter your current password';
                  }
                  if (v.length < 8) return 'Use at least 8 characters';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: next,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'New password *'),
                validator: (v) {
                  if (v == null || v.isEmpty) return 'Enter a new password';
                  if (v.length < 8) return 'Use at least 8 characters';
                  if (v == current.text) return 'Pick a different password';
                  return null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              if (!Backend.isConfigured) {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                      content: Text(
                          'Password change requires a configured Supabase backend.')),
                );
                return;
              }
              final result = await ref
                  .read(authControllerProvider)
                  .updatePassword(next.text);
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              result.when(
                success: (_) => ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Password updated'))),
                failure: (f) => ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(f.message))),
              );
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  Widget _ordersPanel(List<Order> orders) {
    return Panel(
      title: 'My orders',
      trailing: TextButton(
        onPressed: () => Navigator.pushNamed(context, '/orders'),
        child: const Text('View all'),
      ),
      child: orders.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No orders recorded yet.',
                style: TextStyle(color: AppColors.muted),
              ),
            )
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: const [
                  DataColumn(label: Text('Order')),
                  DataColumn(label: Text('Date')),
                  DataColumn(label: Text('Items')),
                  DataColumn(label: Text('Amount')),
                  DataColumn(label: Text('Status')),
                ],
                rows: [
                  for (final o in orders.take(5))
                    DataRow(cells: [
                      DataCell(Text(o.displayId,
                          style: const TextStyle(fontWeight: FontWeight.w700))),
                      DataCell(Text(o.date)),
                      DataCell(SizedBox(
                          width: 320,
                          child: Text(o.items,
                              maxLines: 1, overflow: TextOverflow.ellipsis))),
                      DataCell(Text(o.amountLabel)),
                      DataCell(Tag(
                          label: OrderStatus.label(o.status),
                          color: o.status == OrderStatus.paid ||
                                  o.status == OrderStatus.fulfilled
                              ? AppColors.success
                              : AppColors.indigo)),
                    ]),
                ],
              ),
            ),
    );
  }
}
