import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/brand_data.dart';
import '../../state/cart_provider.dart';
import '../../state/portal_providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/portal_shell.dart';

/// Trainer portal: assigned learners, course progress, and facilitation sessions.
class TrainerPortalScreen extends ConsumerStatefulWidget {
  const TrainerPortalScreen({super.key});

  @override
  ConsumerState<TrainerPortalScreen> createState() =>
      _TrainerPortalScreenState();
}

class _TrainerPortalScreenState extends ConsumerState<TrainerPortalScreen> {
  final _title = TextEditingController();
  final _meetingUrl = TextEditingController();
  String? _selectedCourseId;
  DateTime _scheduledAt = DateTime.now().add(const Duration(days: 3));
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _meetingUrl.dispose();
    super.dispose();
  }

  Future<void> _scheduleSession(String courseId) async {
    if (_title.text.trim().isEmpty || _saving) return;
    setState(() => _saving = true);
    final res = await ref.read(trainerPortalProvider.notifier).createSession(
          courseId: courseId,
          title: _title.text.trim(),
          scheduledAt: _scheduledAt,
          meetingUrl: _meetingUrl.text.trim(),
        );
    if (!mounted) return;
    setState(() => _saving = false);
    res.when(
      success: (_) {
        _title.clear();
        _meetingUrl.clear();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Training session scheduled')),
        );
      },
      failure: (f) => ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(f.message))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final trainer = ref.watch(trainerPortalProvider);
    final catalog =
        ref.watch(coursesProvider).valueOrNull?.dataOrNull ?? Content.courses;
    final courseId = _selectedCourseId ?? catalog.first.id;

    return PortalShell(
      title: 'Trainer / Facilitator Portal',
      subtitle: trainer.demo
          ? 'Preview mode · assigned cohorts and facilitation schedule'
          : 'Manage your assigned learners and training sessions',
      activeRoute: '/trainer',
      items: const [
        PortalNavItem('Trainer dashboard', Icons.co_present_rounded, '/trainer'),
        PortalNavItem('Learning Hub', Icons.school_rounded, '/upskilling'),
        PortalNavItem('Employer portal', Icons.business_rounded, '/employer'),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ResponsiveBuilder(
            builder: (context, type) {
              final tiles = [
                StatTile(
                  value: '${trainer.learners.length}',
                  label: 'Assigned learners',
                  icon: Icons.groups_rounded,
                  accent: AppColors.deepBlue,
                ),
                StatTile(
                  value: '${trainer.sessions.length}',
                  label: 'Training sessions',
                  icon: Icons.event_available_rounded,
                  accent: AppColors.purple,
                ),
                StatTile(
                  value:
                      '${trainer.learners.where((l) => ((l['progress'] as num?)?.toDouble() ?? 0) >= 0.99).length}',
                  label: 'Completed learners',
                  icon: Icons.workspace_premium_rounded,
                  accent: AppColors.success,
                ),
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
              final schedulePanel = Panel(
                title: 'Schedule facilitation session',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: courseId,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Course'),
                      items: [
                        for (final c in catalog)
                          DropdownMenuItem(value: c.id, child: Text(c.title)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _selectedCourseId = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _title,
                      decoration: const InputDecoration(
                        labelText: 'Session title *',
                        hintText: 'e.g. Live EQ Coaching Lab',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _meetingUrl,
                      decoration: const InputDecoration(
                        labelText: 'Meeting link (optional)',
                        hintText: 'https://meet.google.com/...',
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final now = DateTime.now();
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _scheduledAt,
                          firstDate: now,
                          lastDate: now.add(const Duration(days: 365)),
                        );
                        if (picked != null) {
                          setState(() => _scheduledAt = picked);
                        }
                      },
                      icon: const Icon(Icons.calendar_today_rounded, size: 17),
                      label: Text(
                          'Date: ${_scheduledAt.year}-${_scheduledAt.month.toString().padLeft(2, '0')}-${_scheduledAt.day.toString().padLeft(2, '0')}'),
                    ),
                    const SizedBox(height: 16),
                    PrimaryButton(
                      label: _saving ? 'Saving…' : 'Create session',
                      icon: Icons.add_rounded,
                      onPressed:
                          _saving ? () {} : () => _scheduleSession(courseId),
                    ),
                  ],
                ),
              );

              final sessionsPanel = Panel(
                title: 'Upcoming sessions',
                child: trainer.sessions.isEmpty
                    ? const Text('No sessions scheduled yet.',
                        style: TextStyle(color: AppColors.muted))
                    : Column(
                        children: [
                          for (final s in trainer.sessions)
                            Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.bg,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.video_call_rounded,
                                      color: AppColors.purple),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text('${s['title']}',
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w700)),
                                        Text(
                                            '${s['scheduled_at']}'.split('T').first,
                                            style: const TextStyle(
                                                fontSize: 12.5,
                                                color: AppColors.muted)),
                                      ],
                                    ),
                                  ),
                                  Tag(
                                      label: '${s['status'] ?? 'scheduled'}',
                                      color: AppColors.indigo),
                                ],
                              ),
                            ),
                        ],
                      ),
              );

              if (type != ScreenType.desktop) {
                return Column(children: [
                  schedulePanel,
                  const SizedBox(height: 20),
                  sessionsPanel,
                ]);
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: schedulePanel),
                  const SizedBox(width: 20),
                  Expanded(flex: 7, child: sessionsPanel),
                ],
              );
            },
          ),
          const SizedBox(height: 22),
          Panel(
            title: 'Assigned learners progress',
            child: trainer.learners.isEmpty
                ? const Text('No learners assigned to your courses yet.',
                    style: TextStyle(color: AppColors.muted))
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('Learner')),
                        DataColumn(label: Text('Email')),
                        DataColumn(label: Text('Course')),
                        DataColumn(label: Text('Progress')),
                      ],
                      rows: [
                        for (final l in trainer.learners)
                          DataRow(cells: [
                            DataCell(Text('${l['learner_name'] ?? 'Learner'}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600))),
                            DataCell(Text('${l['learner_email'] ?? '—'}')),
                            DataCell(Text('${l['course_title'] ?? '—'}')),
                            DataCell(Text(
                                '${(((l['progress'] as num?)?.toDouble() ?? 0) * 100).round()}%')),
                          ]),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
