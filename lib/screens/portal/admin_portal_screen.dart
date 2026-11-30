import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/backend.dart';
import '../../data/brand_data.dart';
import '../../data/models.dart';
import '../../data/reporting.dart';
import '../../state/auth_controller.dart';
import '../../state/portal_providers.dart';
import '../../state/providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/portal_shell.dart';

class AdminPortalScreen extends ConsumerStatefulWidget {
  const AdminPortalScreen({super.key});

  @override
  ConsumerState<AdminPortalScreen> createState() => _AdminPortalScreenState();
}

class _AdminPortalScreenState extends ConsumerState<AdminPortalScreen> {
  int _section = 0;

  static const _sections = [
    ('Dashboard', Icons.dashboard_rounded),
    ('Users', Icons.manage_accounts_rounded),
    ('Courses', Icons.menu_book_rounded),
    ('Orders', Icons.receipt_long_rounded),
    ('Inventory', Icons.warehouse_rounded),
    ('Enquiries', Icons.mail_outline_rounded),
    ('Reports', Icons.insights_rounded),
    ('Audit Log', Icons.history_rounded),
    ('Settings', Icons.settings_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final adminState = ref.watch(adminPortalProvider);
    final employerState = ref.watch(employerPortalProvider);
    final backendStatus = ref.watch(backendStatusProvider);

    return PortalShell(
      title: _sections[_section].$1,
      subtitle: adminState.demo
          ? 'MT Alchemy Admin Portal · preview mode'
          : 'MT Alchemy Admin Portal · server-authorized management',
      activeRoute: '/admin',
      items: const [
        PortalNavItem(
            'Admin dashboard', Icons.admin_panel_settings_rounded, '/admin'),
        PortalNavItem('Trainer portal', Icons.co_present_rounded, '/trainer'),
        PortalNavItem('Employer portal', Icons.business_rounded, '/employer'),
        PortalNavItem('Learning Hub', Icons.school_rounded, '/upskilling'),
        PortalNavItem('Store', Icons.storefront_rounded, '/store'),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (var i = 0; i < _sections.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            avatar: Icon(_sections[i].$2,
                                size: 17,
                                color: _section == i
                                    ? Colors.white
                                    : AppColors.indigo),
                            label: Text(_sections[i].$1),
                            selected: _section == i,
                            selectedColor: AppColors.deepBlue,
                            labelStyle: TextStyle(
                              color:
                                  _section == i ? Colors.white : AppColors.ink,
                              fontWeight: FontWeight.w700,
                            ),
                            onSelected: (_) => setState(() => _section = i),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Refresh admin data',
                onPressed: () =>
                    ref.read(adminPortalProvider.notifier).refresh(),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (!adminState.loaded)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 60),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            _body(adminState, employerState, backendStatus),
        ],
      ),
    );
  }

  Widget _body(
    AdminPortalState admin,
    EmployerPortalState employer,
    BackendStatus backendStatus,
  ) {
    switch (_section) {
      case 0:
        return _dashboard(admin, employer, backendStatus);
      case 1:
        return _users(admin);
      case 2:
        return _courses(admin);
      case 3:
        return _orders(admin);
      case 4:
        return _inventory(admin);
      case 5:
        return _enquiries(admin);
      case 6:
        return _reports(admin, employer);
      case 7:
        return _auditLog(admin);
      case 8:
      default:
        return _settings(admin, backendStatus);
    }
  }

  Widget _dashboard(
    AdminPortalState admin,
    EmployerPortalState employer,
    BackendStatus backendStatus,
  ) {
    final revenue = admin.orders.fold<double>(
      0,
      (sum, o) =>
          sum + (((o['amount'] as num?)?.toDouble()) ?? 0),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ResponsiveBuilder(
          builder: (context, type) {
            final tiles = [
              StatTile(
                value: '${admin.users.length}',
                label: 'Registered users',
                icon: Icons.people_rounded,
                accent: AppColors.deepBlue,
              ),
              StatTile(
                value: '${admin.courses.length}',
                label: 'Courses',
                icon: Icons.menu_book_rounded,
                accent: AppColors.purple,
              ),
              StatTile(
                value: '${admin.orders.length}',
                label: 'Orders',
                icon: Icons.receipt_long_rounded,
                accent: AppColors.indigo,
              ),
              StatTile(
                value: 'RM${revenue.toStringAsFixed(0)}',
                label: 'Order total',
                icon: Icons.payments_rounded,
                accent: AppColors.success,
              ),
              StatTile(
                value: '${admin.enquiries.length}',
                label: 'Enquiries',
                icon: Icons.mail_outline_rounded,
                accent: AppColors.teal,
              ),
              StatTile(
                value: Backend.statusLabel,
                label: 'Backend status',
                icon: Icons.cloud_done_rounded,
                accent: backendStatus == BackendStatus.connected
                    ? AppColors.success
                    : AppColors.warning,
              ),
            ];
            final cross = type == ScreenType.mobile
                ? 1
                : type == ScreenType.tablet
                    ? 2
                    : 3;
            final rows = <Widget>[];
            for (var i = 0; i < tiles.length; i += cross) {
              final chunk = tiles.skip(i).take(cross).toList();
              rows.add(Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Row(
                  children: [
                    for (var j = 0; j < chunk.length; j++) ...[
                      if (j > 0) const SizedBox(width: 16),
                      Expanded(child: chunk[j]),
                    ],
                    if (chunk.length < cross)
                      for (var k = chunk.length; k < cross; k++)
                        const Expanded(child: SizedBox()),
                  ],
                ),
              ));
            }
            return Column(children: rows);
          },
        ),
        Panel(
          title: 'Recent audit events',
          child: admin.auditLog.isEmpty
              ? Text(
                  Backend.isConfigured
                      ? 'No audit events recorded yet.'
                      : 'Audit log is recorded server-side when Supabase is configured.',
                  style: const TextStyle(color: AppColors.muted),
                )
              : Column(
                  children: [
                    for (final a in admin.auditLog.take(6))
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.security_rounded,
                            size: 18, color: AppColors.indigo),
                        title: Text('${a['action']} · ${a['target_id'] ?? ''}'),
                        subtitle: Text('${a['created_at']}'.split('.').first),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _users(AdminPortalState admin) {
    return Panel(
      title: 'Users & role assignments',
      child: admin.users.isEmpty
          ? const EmptyState(
              icon: Icons.manage_accounts_outlined,
              title: 'No users loaded',
              message:
                  'User management requires an authenticated administrator with a configured backend.',
            )
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: const [
                  DataColumn(label: Text('Name')),
                  DataColumn(label: Text('Email')),
                  DataColumn(label: Text('Role')),
                  DataColumn(label: Text('Verified')),
                  DataColumn(label: Text('Change role')),
                ],
                rows: [
                  for (final u in admin.users)
                    DataRow(cells: [
                      DataCell(Text('${u['display_name'] ?? 'User'}',
                          style: const TextStyle(fontWeight: FontWeight.w600))),
                      DataCell(Text('${u['email'] ?? '—'}')),
                      DataCell(Tag(
                          label: '${u['role'] ?? 'learner'}',
                          color: AppColors.purple)),
                      DataCell(Icon(
                        u['email_verified'] == true
                            ? Icons.verified_rounded
                            : Icons.pending_outlined,
                        size: 18,
                        color: u['email_verified'] == true
                            ? AppColors.success
                            : AppColors.muted,
                      )),
                      DataCell(
                        DropdownButton<String>(
                          value: '${u['role'] ?? 'learner'}',
                          items: const [
                            DropdownMenuItem(
                                value: 'learner', child: Text('learner')),
                            DropdownMenuItem(
                                value: 'employer', child: Text('employer')),
                            DropdownMenuItem(
                                value: 'trainer', child: Text('trainer')),
                            DropdownMenuItem(
                                value: 'administrator',
                                child: Text('administrator')),
                          ],
                          onChanged: (nextRole) async {
                            if (nextRole == null) return;
                            final res = await ref
                                .read(adminPortalProvider.notifier)
                                .setUserRole('${u['id']}', nextRole);
                            if (!mounted) return;
                            res.when(
                              success: (_) => ScaffoldMessenger.of(context)
                                  .showSnackBar(SnackBar(
                                      content:
                                          Text('Role updated to $nextRole'))),
                              failure: (f) => ScaffoldMessenger.of(context)
                                  .showSnackBar(
                                      SnackBar(content: Text(f.message))),
                            );
                          },
                        ),
                      ),
                    ]),
                ],
              ),
            ),
    );
  }

  Widget _courses(AdminPortalState admin) {
    return Panel(
      title: 'Courses catalogue',
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columns: const [
            DataColumn(label: Text('Title')),
            DataColumn(label: Text('Category')),
            DataColumn(label: Text('Instructor')),
            DataColumn(label: Text('Modules')),
            DataColumn(label: Text('Published')),
          ],
          rows: [
            for (final c in admin.courses)
              DataRow(cells: [
                DataCell(Text('${c['title']}',
                    style: const TextStyle(fontWeight: FontWeight.w600))),
                DataCell(Text('${c['category'] ?? '—'}')),
                DataCell(Text('${c['instructor'] ?? '—'}')),
                DataCell(Text('${c['modules'] ?? 0}')),
                DataCell(
                  Switch(
                    value: c['is_published'] == true,
                    onChanged: Backend.isConfigured
                        ? (v) async {
                            final res = await ref
                                .read(adminPortalProvider.notifier)
                                .toggleCoursePublished('${c['id']}', v);
                            if (!mounted) return;
                            if (res.isFailure) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                    content: Text(
                                        res.failureOrNull?.message ?? 'Error')),
                              );
                            }
                          }
                        : null,
                  ),
                ),
              ]),
          ],
        ),
      ),
    );
  }

  Widget _orders(AdminPortalState admin) {
    return Panel(
      title: 'Platform orders',
      child: admin.orders.isEmpty
          ? const Text('No orders recorded.',
              style: TextStyle(color: AppColors.muted))
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: const [
                  DataColumn(label: Text('Order ID')),
                  DataColumn(label: Text('Customer')),
                  DataColumn(label: Text('Type')),
                  DataColumn(label: Text('Amount')),
                  DataColumn(label: Text('Status')),
                ],
                rows: [
                  for (final o in admin.orders)
                    DataRow(cells: [
                      DataCell(Text('${o['display_id'] ?? o['id']}',
                          style: const TextStyle(fontWeight: FontWeight.w700))),
                      DataCell(Text('${o['customer_name'] ?? '—'}')),
                      DataCell(Text('${o['type'] ?? 'digital'}')),
                      DataCell(Text('RM${o['amount'] ?? 0}')),
                      DataCell(
                        DropdownButton<String>(
                          value: OrderStatus.all.contains('${o['status']}')
                              ? '${o['status']}'
                              : OrderStatus.pending,
                          items: [
                            for (final s in OrderStatus.all)
                              DropdownMenuItem(
                                  value: s, child: Text(OrderStatus.label(s))),
                          ],
                          onChanged: Backend.isConfigured
                              ? (next) async {
                                  if (next == null) return;
                                  await ref
                                      .read(adminPortalProvider.notifier)
                                      .setOrderStatus('${o['id']}', next);
                                }
                              : null,
                        ),
                      ),
                    ]),
                ],
              ),
            ),
    );
  }

  Widget _inventory(AdminPortalState admin) {
    return Panel(
      title: 'Product inventory',
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columns: const [
            DataColumn(label: Text('Product')),
            DataColumn(label: Text('Category')),
            DataColumn(label: Text('Price')),
            DataColumn(label: Text('Stock')),
            DataColumn(label: Text('Adjust')),
          ],
          rows: [
            for (final p in admin.products)
              DataRow(cells: [
                DataCell(Text(p.name,
                    style: const TextStyle(fontWeight: FontWeight.w600))),
                DataCell(Text(p.category)),
                DataCell(Text('RM${p.price.toStringAsFixed(2)}')),
                DataCell(Text('${p.stock}')),
                DataCell(Row(
                  children: [
                    IconButton(
                      onPressed: Backend.isConfigured
                          ? () => ref
                              .read(adminPortalProvider.notifier)
                              .adjustStock(p.id, -1)
                          : null,
                      icon: const Icon(Icons.remove_circle_outline_rounded,
                          size: 18),
                    ),
                    IconButton(
                      onPressed: Backend.isConfigured
                          ? () => ref
                              .read(adminPortalProvider.notifier)
                              .adjustStock(p.id, 5)
                          : null,
                      icon: const Icon(Icons.add_circle_outline_rounded,
                          size: 18),
                    ),
                  ],
                )),
              ]),
          ],
        ),
      ),
    );
  }

  Widget _enquiries(AdminPortalState admin) {
    return Panel(
      title: 'Contact enquiries',
      child: admin.enquiries.isEmpty
          ? const Text('No enquiries submitted yet.',
              style: TextStyle(color: AppColors.muted))
          : Column(
              children: [
                for (final e in admin.enquiries)
                  ListTile(
                    leading: const Icon(Icons.mail_outline_rounded,
                        color: AppColors.purple),
                    title: Text('${e['name']} · ${e['type'] ?? 'General'}'),
                    subtitle: Text('${e['email']} — ${e['message']}'),
                  ),
              ],
            ),
    );
  }

  Widget _reports(AdminPortalState admin, EmployerPortalState employer) {
    final stats = Reporting.reportStats(employer.roster);
    return Panel(
      title: 'Operational metrics',
      child: Wrap(
        spacing: 24,
        runSpacing: 14,
        children: [
          Text('Users: ${admin.users.length}',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          Text('Orders: ${admin.orders.length}',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          Text('Roster enrolments: ${stats.enrolments}',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          Text('Roster completion rate: ${stats.completionRate}%',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          Text('Services listed: ${Content.services.length}',
              style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _auditLog(AdminPortalState admin) {
    return Panel(
      title: 'Security & admin audit log',
      child: admin.auditLog.isEmpty
          ? const Text('No audit records loaded.',
              style: TextStyle(color: AppColors.muted))
          : Column(
              children: [
                for (final a in admin.auditLog)
                  ListTile(
                    leading: const Icon(Icons.verified_user_outlined,
                        color: AppColors.deepBlue),
                    title: Text('${a['action']}'),
                    subtitle: Text(
                        'Target: ${a['target_id'] ?? '—'} · ${a['detail'] ?? ''}'),
                    trailing: Text('${a['created_at']}'.split('T').first,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.muted)),
                  ),
              ],
            ),
    );
  }

  Widget _settings(AdminPortalState admin, BackendStatus backendStatus) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Panel(
          title: 'Backend health & diagnostics',
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Status: ${Backend.statusLabel}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(height: 4),
                    Text(Backend.diagnosticMessage,
                        style: const TextStyle(
                            color: AppColors.muted, fontSize: 13)),
                  ],
                ),
              ),
              PrimaryButton(
                label: 'Check health',
                compact: true,
                onPressed: () =>
                    ref.read(backendStatusProvider.notifier).retry(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Panel(
          title: 'Feature flags',
          child: Column(
            children: [
              for (final entry in admin.featureFlags.entries)
                SwitchListTile(
                  title: Text(entry.key),
                  value: entry.value == true,
                  onChanged: (v) => ref
                      .read(adminPortalProvider.notifier)
                      .setFeatureFlag(entry.key, v),
                ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: GhostButton(
                  label: 'Sign out',
                  compact: true,
                  onPressed: () async {
                    await ref.read(authControllerProvider).signOut();
                    if (mounted) {
                      Navigator.pushNamedAndRemoveUntil(
                          context, '/login', (r) => false);
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
