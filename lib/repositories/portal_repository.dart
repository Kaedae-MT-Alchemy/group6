import '../core/backend.dart';
import '../core/result.dart';
import '../data/models.dart';
import '../data/reporting.dart';

/// Organisation-scoped portal data. Every query is bounded by the
/// caller's organization_id from the trusted profile — never by a
/// client-supplied id alone.
class PortalRepository {
  PortalRepository({required this.organizationId});

  final String? organizationId;

  void _requireOrg() {
    if (organizationId == null || organizationId!.isEmpty) {
      throw const AppFailure.unauthorized(
          'Join or create an organisation workspace to use the employer portal.');
    }
  }

  Future<Result<List<Employee>>> employees() async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      _requireOrg();
      final rows = await Backend.client
          .from('employees')
          .select()
          .eq('organization_id', organizationId!)
          .order('name');
      return Success([
        for (final r in rows) Employee.fromJson(r),
      ]);
    } on AppFailure catch (f) {
      return Failure(f);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not load employees.'));
    }
  }

  Future<Result<Employee>> invite({
    required String name,
    required String email,
    required String department,
    String role = 'Learner',
  }) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      _requireOrg();
      final row = await Backend.client.rpc('invite_employee', params: {
        'p_organization_id': organizationId,
        'p_name': name.trim(),
        'p_email': email.trim().toLowerCase(),
        'p_department': department.trim(),
        'p_role': role,
      });
      if (row is Map<String, dynamic>) {
        return Success(Employee.fromJson(row));
      }
      return const Failure(
          AppFailure('Invitation could not be created.', code: 'conflict'));
    } on AppFailure catch (f) {
      return Failure(f);
    } on Exception catch (e) {
      return Failure(AppFailure.fromObject(e,
          fallback: 'Could not invite that employee.'));
    }
  }

  Future<Result<void>> removeEmployee(String employeeId) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      _requireOrg();
      await Backend.client
          .from('employees')
          .delete()
          .eq('id', employeeId)
          .eq('organization_id', organizationId!);
      return const Success(null);
    } on AppFailure catch (f) {
      return Failure(f);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not remove that employee.'));
    }
  }

  Future<Result<List<Map<String, dynamic>>>> assignments() async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      _requireOrg();
      final rows = await Backend.client
          .from('course_assignments')
          .select('id, course_id, courses(title), employee_ids, deadline, assigned_at, assigned_by')
          .eq('organization_id', organizationId!)
          .order('assigned_at', ascending: false);
      return Success([
        for (final r in rows) r,
      ]);
    } on AppFailure catch (f) {
      return Failure(f);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not load assignments.'));
    }
  }

  Future<Result<void>> assignCourse({
    required String courseId,
    required List<String> employeeIds,
    required DateTime deadline,
  }) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      _requireOrg();
      await Backend.client.from('course_assignments').insert({
        'organization_id': organizationId,
        'course_id': courseId,
        'employee_ids': employeeIds,
        'deadline': deadline.toUtc().toIso8601String(),
        'assigned_at': DateTime.now().toUtc().toIso8601String(),
        'assigned_by': Backend.client.auth.currentUser?.id,
      });
      return const Success(null);
    } on AppFailure catch (f) {
      return Failure(f);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not assign that course.'));
    }
  }

  /// Reports derived only from persisted employee/progress rows.
  Future<Result<ReportBundle>> reports() async {
    final emps = await employees();
    final list = emps.dataOrNull;
    if (list == null) {
      return Failure(emps.failureOrNull ?? const AppFailure("Unavailable"));
    }
    return Success(ReportBundle(
      stats: Reporting.reportStats(list),
      departments: Reporting.departmentPerformance(list),
      employees: list,
      csv: Reporting.performanceCsv(list),
    ));
  }
}

class ReportBundle {
  final ReportStats stats;
  final List<DeptPerformance> departments;
  final List<Employee> employees;
  final String csv;

  const ReportBundle({
    required this.stats,
    required this.departments,
    required this.employees,
    required this.csv,
  });
}

/// Admin operations (all require `administrator` role on the server).
class AdminRepository {
  Future<Result<List<Map<String, dynamic>>>> users() async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      final rows = await Backend.client
          .from('profiles')
          .select('id, email, display_name, role, organization_id, created_at, email_verified')
          .order('created_at', ascending: false)
          .limit(500);
      return Success([
        for (final r in rows) r,
      ]);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not load users.'));
    }
  }

  Future<Result<void>> setUserRole(String userId, String role) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    if (!const {'learner', 'employer', 'trainer', 'administrator'}
        .contains(role)) {
      return const Failure(AppFailure('Unknown role.', code: 'validation'));
    }
    try {
      await Backend.client
          .from('profiles')
          .update({'role': role}).eq('id', userId);
      await Backend.client.from('audit_log').insert({
        'actor_id': Backend.client.auth.currentUser?.id,
        'action': 'set_user_role',
        'target_id': userId,
        'detail': {'role': role},
      });
      return const Success(null);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not update that role.'));
    }
  }

  Future<Result<Map<String, dynamic>>> featureFlags() async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      final rows =
          await Backend.client.from('feature_flags').select('key, value, description');
      final map = <String, dynamic>{};
      for (final r in rows) {
        map['${r['key']}'] = r['value'];
      }
      return Success(map);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not load settings.'));
    }
  }

  Future<Result<void>> setFeatureFlag(String key, dynamic value) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      await Backend.client
          .from('feature_flags')
          .update({
            'value': value,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('key', key);
      await Backend.client.from('audit_log').insert({
        'actor_id': Backend.client.auth.currentUser?.id,
        'action': 'set_feature_flag',
        'target_id': key,
        'detail': {'value': value},
      });
      return const Success(null);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not save that setting.'));
    }
  }

  Future<Result<List<Map<String, dynamic>>>> auditLog() async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      final rows = await Backend.client
          .from('audit_log')
          .select('id, actor_id, action, target_id, detail, created_at')
          .order('created_at', ascending: false)
          .limit(100);
      return Success([
        for (final r in rows) r,
      ]);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not load the audit log.'));
    }
  }

  Future<Result<List<Map<String, dynamic>>>> ordersOverview() async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      final rows = await Backend.client
          .from('orders')
          .select('id, display_id, amount, status, customer_name, created_at, type')
          .order('created_at', ascending: false)
          .limit(200);
      return Success([
        for (final r in rows) r,
      ]);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not load orders.'));
    }
  }

  Future<Result<List<Map<String, dynamic>>>> enquiriesOverview() async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      final rows = await Backend.client
          .from('enquiries')
          .select('id, name, email, type, message, created_at')
          .order('created_at', ascending: false)
          .limit(200);
      return Success([for (final r in rows) r]);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not load enquiries.'));
    }
  }

  Future<Result<List<Map<String, dynamic>>>> coursesOverview() async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      final rows = await Backend.client
          .from('courses')
          .select('id, title, category, instructor, duration, modules, price, is_published')
          .order('created_at', ascending: false);
      return Success([for (final r in rows) r]);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not load courses.'));
    }
  }

  Future<Result<void>> setCoursePublished(String courseId, bool published) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      await Backend.client
          .from('courses')
          .update({
            'is_published': published,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', courseId);
      await Backend.client.from('audit_log').insert({
        'actor_id': Backend.client.auth.currentUser?.id,
        'action': 'set_course_published',
        'target_id': courseId,
        'detail': {'is_published': published},
      });
      return const Success(null);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not update course status.'));
    }
  }

  Future<Result<void>> setOrderStatus(String orderId, String status) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      await Backend.client.from('orders').update({
        'status': status,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', orderId);
      await Backend.client.from('audit_log').insert({
        'actor_id': Backend.client.auth.currentUser?.id,
        'action': 'set_order_status',
        'target_id': orderId,
        'detail': {'status': status},
      });
      return const Success(null);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not update order status.'));
    }
  }
}

/// Trainer-scoped courses, assigned learners, and live training sessions.
class TrainerRepository {
  Future<Result<List<Map<String, dynamic>>>> assignedLearners() async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      final rows = await Backend.client.rpc('trainer_assigned_learners');
      if (rows is List) {
        return Success([
          for (final r in rows) Map<String, dynamic>.from(r as Map),
        ]);
      }
      return const Success([]);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not load assigned learners.'));
    }
  }

  Future<Result<List<Map<String, dynamic>>>> mySessions() async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    final uid = Backend.client.auth.currentUser?.id;
    if (uid == null) return const Failure(AppFailure.unauthorized());
    try {
      final rows = await Backend.client
          .from('training_sessions')
          .select('id, course_id, title, scheduled_at, duration_minutes, meeting_url, status, notes, courses(title)')
          .eq('trainer_id', uid)
          .order('scheduled_at', ascending: true);
      return Success([for (final r in rows) r]);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not load training sessions.'));
    }
  }

  Future<Result<void>> createSession({
    required String courseId,
    required String title,
    required DateTime scheduledAt,
    int durationMinutes = 90,
    String? meetingUrl,
    String? notes,
  }) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    final uid = Backend.client.auth.currentUser?.id;
    if (uid == null) return const Failure(AppFailure.unauthorized());
    try {
      await Backend.client.from('training_sessions').insert({
        'course_id': courseId,
        'trainer_id': uid,
        'title': title.trim(),
        'scheduled_at': scheduledAt.toUtc().toIso8601String(),
        'duration_minutes': durationMinutes,
        if (meetingUrl != null && meetingUrl.trim().isNotEmpty)
          'meeting_url': meetingUrl.trim(),
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      });
      return const Success(null);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not schedule session.'));
    }
  }

  Future<Result<void>> updateSessionStatus(String sessionId, String status) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      await Backend.client
          .from('training_sessions')
          .update({'status': status}).eq('id', sessionId);
      return const Success(null);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not update session status.'));
    }
  }
}
