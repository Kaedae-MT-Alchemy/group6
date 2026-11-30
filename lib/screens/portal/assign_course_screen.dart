import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/brand_data.dart';
import '../../data/models.dart';
import '../../state/cart_provider.dart';
import '../../state/portal_providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/portal_shell.dart';
import 'employer_dashboard_screen.dart';

class AssignCourseScreen extends ConsumerStatefulWidget {
  const AssignCourseScreen({super.key});

  @override
  ConsumerState<AssignCourseScreen> createState() => _AssignCourseScreenState();
}

class _AssignCourseScreenState extends ConsumerState<AssignCourseScreen> {
  String? _courseId;
  final Set<int> _selected = {0};
  DateTime _deadlineDate = DateTime.now().add(const Duration(days: 14));
  bool _notify = true;
  bool _submitting = false;

  String get _deadlineLabel =>
      '${_deadlineDate.day} ${_month(_deadlineDate.month)} ${_deadlineDate.year}';

  @override
  Widget build(BuildContext context) {
    final portal = ref.watch(employerPortalProvider);
    final roster = portal.roster;
    final catalog =
        ref.watch(coursesProvider).valueOrNull?.dataOrNull ?? Content.courses;
    final selectedId = _courseId ?? catalog.first.id;
    final course = catalog.firstWhere(
      (c) => c.id == selectedId,
      orElse: () => catalog.first,
    );
    final departments = <String>{
      for (final e in roster) e.department,
    };

    return PortalShell(
      title: 'Corporate course assignment',
      subtitle: 'Select a course, choose employees and set a deadline',
      activeRoute: '/employer/assign',
      items: EmployerDashboardScreen.items,
      child: ResponsiveBuilder(
        builder: (context, type) {
          final picker = Panel(
            title: '1 · Choose a course',
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 560),
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final c in catalog)
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setState(() => _courseId = c.id),
                        child: AnimatedContainer(
                          duration: 180.ms,
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: course.id == c.id
                                ? AppColors.purpleSoft
                                : AppColors.bg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: course.id == c.id
                                  ? AppColors.purple
                                  : AppColors.border,
                            ),
                          ),
                          child: Row(
                            children: [
                              NetworkImg(
                                url: c.image,
                                width: 50,
                                height: 50,
                                radius: BorderRadius.circular(10),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(c.title,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 14)),
                                    const SizedBox(height: 3),
                                    Text('${c.modules} modules · ${c.duration}',
                                        style: const TextStyle(
                                            fontSize: 12,
                                            color: AppColors.muted)),
                                  ],
                                ),
                              ),
                              if (course.id == c.id)
                                const Icon(Icons.check_circle_rounded,
                                    color: AppColors.purple, size: 20),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );

          final assign = Panel(
            title: '2 · Assign',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Select employees',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 14),
                if (roster.isEmpty)
                  const Text('No employees on roster yet. Add employees first.',
                      style: TextStyle(color: AppColors.muted))
                else
                  for (final dept in departments) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(dept.toUpperCase(),
                          style: const TextStyle(
                              fontSize: 11,
                              letterSpacing: 1.2,
                              fontWeight: FontWeight.w800,
                              color: AppColors.muted)),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var i = 0; i < roster.length; i++)
                          if (roster[i].department == dept)
                            FilterChip(
                              avatar: CircleAvatar(
                                radius: 10,
                                backgroundColor: AppColors.deepBlue,
                                child: Text(
                                  roster[i].name.isEmpty
                                      ? '?'
                                      : roster[i].name[0],
                                  style: const TextStyle(
                                      fontSize: 10,
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800),
                                ),
                              ),
                              label: Text(roster[i].name),
                              selected: _selected.contains(i),
                              selectedColor: AppColors.purpleSoft,
                              checkmarkColor: AppColors.purple,
                              onSelected: (sel) => setState(() {
                                sel ? _selected.add(i) : _selected.remove(i);
                              }),
                            ),
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],
                const Divider(),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Deadline',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 13.5)),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: () async {
                              final now = DateTime.now();
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _deadlineDate,
                                firstDate: now,
                                lastDate: now.add(const Duration(days: 730)),
                              );
                              if (picked != null) {
                                setState(() => _deadlineDate = picked);
                              }
                            },
                            icon: const Icon(Icons.calendar_month_rounded,
                                size: 18),
                            label: Text(_deadlineLabel),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Notify employees',
                            style: TextStyle(fontSize: 14)),
                        subtitle: const Text('In-app + email',
                            style: TextStyle(fontSize: 12)),
                        value: _notify,
                        onChanged: (v) => setState(() => _notify = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    PrimaryButton(
                      label: _submitting ? 'Assigning…' : 'Assign Course',
                      icon: Icons.send_rounded,
                      onPressed: _selected.isEmpty || roster.isEmpty || _submitting
                          ? null
                          : () => _confirm(context, course, roster),
                    ),
                    const SizedBox(width: 12),
                    Text(
                        '${_selected.where((i) => i < roster.length).length} employee(s) selected',
                        style: const TextStyle(
                            fontSize: 13.5, color: AppColors.muted)),
                  ],
                ),
              ],
            ),
          );

          if (type == ScreenType.mobile) {
            return Column(
                children: [picker, const SizedBox(height: 20), assign]);
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 5, child: picker),
              const SizedBox(width: 20),
              Expanded(flex: 7, child: assign),
            ],
          );
        },
      ),
    );
  }

  String _month(int m) => const [
        'January', 'February', 'March', 'April', 'May', 'June', 'July',
        'August', 'September', 'October', 'November', 'December'
      ][m - 1];

  Future<void> _confirm(
      BuildContext context, Course course, List<Employee> roster) async {
    final valid = _selected.where((i) => i < roster.length).toList()..sort();
    if (valid.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one employee')),
      );
      return;
    }
    final chosen = [for (final i in valid) roster[i]];
    setState(() => _submitting = true);
    final res = await ref.read(employerPortalProvider.notifier).assignCourse(
          course: course,
          employees: chosen,
          deadline: _deadlineDate,
        );
    if (!mounted) return;
    setState(() => _submitting = false);

    res.when(
      success: (_) {
        showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Row(
              children: [
                Icon(Icons.check_circle_rounded, color: AppColors.success),
                SizedBox(width: 10),
                Text('Course assigned'),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '“${course.title}” assigned to ${chosen.length} employee(s): ${chosen.map((e) => e.name).join(', ')}.',
                  style: const TextStyle(height: 1.6),
                ),
                const SizedBox(height: 10),
                Text('Deadline: $_deadlineLabel',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                if (_notify)
                  const Text('Employees will receive an in-app notification.',
                      style: TextStyle(fontSize: 13, color: AppColors.muted)),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.pushNamed(context, '/employer/reports');
                },
                child: const Text('View progress'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Done'),
              ),
            ],
          ),
        );
      },
      failure: (f) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(f.message)));
      },
    );
  }
}
