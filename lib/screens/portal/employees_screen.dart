import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models.dart';
import '../../state/portal_providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/portal_shell.dart';
import 'employer_dashboard_screen.dart';

class EmployeesScreen extends ConsumerStatefulWidget {
  const EmployeesScreen({super.key});

  @override
  ConsumerState<EmployeesScreen> createState() => _EmployeesScreenState();
}

class _EmployeesScreenState extends ConsumerState<EmployeesScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  String _dept = 'Human Resources';
  String _role = 'Learner';
  bool _submitting = false;

  static const _departments = [
    'Human Resources',
    'Finance',
    'Operations',
    'Sales',
    'Marketing',
    'IT',
  ];

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (!_formKey.currentState!.validate() || _submitting) return;
    final roster = ref.read(employerPortalProvider).roster;
    final email = _email.text.trim();
    if (roster.any((e) => e.email.toLowerCase() == email.toLowerCase())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('That email is already on the roster')),
      );
      return;
    }
    setState(() => _submitting = true);
    final res = await ref.read(employerPortalProvider.notifier).inviteEmployee(
          name: _name.text.trim(),
          email: email,
          department: _dept,
          role: _role,
        );
    if (!mounted) return;
    setState(() => _submitting = false);
    res.when(
      success: (_) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Invitation recorded for $email')),
        );
        _name.clear();
        _email.clear();
      },
      failure: (f) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(f.message)));
      },
    );
  }

  void _confirmRemove(Employee emp) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Remove employee?'),
        content: Text(
          '${emp.name} will be removed from the organisation roster and excluded from future reports.',
          style: const TextStyle(height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () async {
              Navigator.pop(ctx);
              final res = await ref
                  .read(employerPortalProvider.notifier)
                  .removeEmployee(emp);
              if (!mounted) return;
              res.when(
                success: (_) => ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('${emp.name} removed from roster')),
                ),
                failure: (f) => ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(f.message))),
              );
            },
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }

  void _bulkImport() {
    final controller = TextEditingController();
    String? error;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Bulk import (CSV)'),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Paste one employee per line as:  Full name, work email, Department',
                  style: TextStyle(fontSize: 13.5, height: 1.5),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    hintText:
                        'Aina Lim, aina@abcsdn.my, Marketing\nRavi Kumar, ravi@abcsdn.my, IT',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (error != null) ...[
                  const SizedBox(height: 10),
                  Text(error!,
                      style: const TextStyle(
                          color: AppColors.danger, fontSize: 13)),
                ],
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
                final emailRe =
                    RegExp(r'^[\w\.\-]+@([\w\-]+\.)+[\w\-]{2,4}$');
                final roster = ref.read(employerPortalProvider).roster;
                var added = 0;
                final problems = <String>[];
                final lines = controller.text.split('\n');
                for (var i = 0; i < lines.length; i++) {
                  final line = lines[i].trim();
                  if (line.isEmpty) continue;
                  final parts = line.split(',').map((p) => p.trim()).toList();
                  if (parts.length != 3 ||
                      parts[0].isEmpty ||
                      !emailRe.hasMatch(parts[1]) ||
                      parts[2].isEmpty) {
                    problems.add(
                        'Line ${i + 1}: expected “Name, email, Department”');
                    continue;
                  }
                  if (roster.any(
                      (e) => e.email.toLowerCase() == parts[1].toLowerCase())) {
                    problems.add('Line ${i + 1}: already on the roster');
                    continue;
                  }
                  final res = await ref
                      .read(employerPortalProvider.notifier)
                      .inviteEmployee(
                        name: parts[0],
                        email: parts[1],
                        department: parts[2],
                      );
                  if (res.isSuccess) {
                    added++;
                  } else {
                    problems.add(
                        'Line ${i + 1}: ${res.failureOrNull?.message ?? 'failed'}');
                  }
                }
                if (added == 0 && problems.isEmpty) {
                  setDialogState(
                      () => error = 'Paste at least one employee line first.');
                  return;
                }
                if (ctx.mounted) Navigator.pop(ctx);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                      content: Text(problems.isEmpty
                          ? '$added employee(s) added'
                          : '$added added · ${problems.length} skipped (${problems.first})')),
                );
              },
              child: const Text('Import'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final portal = ref.watch(employerPortalProvider);
    final roster = portal.roster;

    return PortalShell(
      title: 'Employee management',
      subtitle: 'Add, invite and track learners in your organization',
      activeRoute: '/employer/employees',
      items: EmployerDashboardScreen.items,
      child: ResponsiveBuilder(
        builder: (context, type) {
          final form = Panel(
            title: 'Add an employee',
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                      'Invite an employee by email. They join the organisation roster and appear in reports.',
                      style: TextStyle(fontSize: 13.5, height: 1.6)),
                  const SizedBox(height: 18),
                  TextFormField(
                    controller: _name,
                    decoration: const InputDecoration(
                      labelText: 'Full name *',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Name is required'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Work email *',
                      hintText: 'name@company.my',
                      prefixIcon: Icon(Icons.mail_outline_rounded),
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return 'Email address is required';
                      }
                      if (!RegExp(r'^[\w\.\-]+@([\w\-]+\.)+[\w\-]{2,4}$')
                          .hasMatch(v.trim())) {
                        return 'Invalid email format';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: _dept,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Department *',
                      prefixIcon: Icon(Icons.business_rounded),
                    ),
                    items: [
                      for (final d in _departments)
                        DropdownMenuItem(value: d, child: Text(d)),
                    ],
                    onChanged: (v) => setState(() => _dept = v!),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: _role,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Role',
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                    items: const [
                      DropdownMenuItem(
                          value: 'Learner', child: Text('Learner')),
                      DropdownMenuItem(
                          value: 'Department Lead',
                          child: Text('Department Lead')),
                    ],
                    onChanged: (v) => setState(() => _role = v ?? 'Learner'),
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      PrimaryButton(
                        label: _submitting ? 'Saving…' : 'Add employee',
                        icon: Icons.person_add_alt_1_rounded,
                        onPressed: _submitting ? () {} : _add,
                      ),
                      GhostButton(
                        label: 'Bulk import CSV',
                        compact: true,
                        onPressed: _bulkImport,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );

          final table = Panel(
            title: 'Employees',
            trailing: Tag(
                label: '${roster.length} active', color: AppColors.success),
            child: roster.isEmpty
                ? const EmptyState(
                    icon: Icons.groups_outlined,
                    title: 'No employees yet',
                    message:
                        'Add your first employee with the form to start assigning courses.',
                  )
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('Employee')),
                        DataColumn(label: Text('Department')),
                        DataColumn(label: Text('Email')),
                        DataColumn(label: Text('Learning status')),
                        DataColumn(label: Text('Action')),
                      ],
                      rows: [
                        for (final e in roster)
                          DataRow(cells: [
                            DataCell(Row(
                              children: [
                                CircleAvatar(
                                  radius: 15,
                                  backgroundColor: AppColors.purpleSoft,
                                  child: Text(
                                    e.name.isEmpty ? '?' : e.name[0],
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13,
                                        color: AppColors.purple),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(e.name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600)),
                              ],
                            )),
                            DataCell(Text(e.department)),
                            DataCell(Text(e.email.isEmpty ? '—' : e.email)),
                            DataCell(Tag(
                              label: e.status,
                              color: e.status == 'Completed'
                                  ? AppColors.success
                                  : e.status == 'Not Started' ||
                                          e.status == 'Invited'
                                      ? AppColors.muted
                                      : AppColors.indigo,
                            )),
                            DataCell(Row(
                              children: [
                                IconButton(
                                  tooltip: 'Assign course',
                                  onPressed: () => Navigator.pushNamed(
                                      context, '/employer/assign'),
                                  icon: const Icon(Icons.assignment_outlined,
                                      size: 19),
                                ),
                                IconButton(
                                  tooltip: 'Remove',
                                  onPressed: () => _confirmRemove(e),
                                  icon: const Icon(Icons.delete_outline_rounded,
                                      size: 19, color: AppColors.danger),
                                ),
                              ],
                            )),
                          ]),
                      ],
                    ),
                  ),
          );

          if (type != ScreenType.desktop) {
            return Column(
                children: [form, const SizedBox(height: 20), table]);
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 360, child: form),
              const SizedBox(width: 20),
              Expanded(child: table),
            ],
          );
        },
      ),
    );
  }
}
