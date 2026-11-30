import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../core/result.dart';
import '../data/brand_data.dart';
import '../data/models.dart';
import '../repositories/portal_repository.dart';
import 'providers.dart';

final trainerRepositoryProvider =
    Provider<TrainerRepository>((ref) => TrainerRepository());

/// Employer portal state backed by [PortalRepository] (or dev preview fallback).
class EmployerPortalState {
  final List<Employee> roster;
  final List<Map<String, dynamic>> assignments;
  final bool loaded;
  final bool demo;
  final String? error;

  const EmployerPortalState({
    this.roster = const [],
    this.assignments = const [],
    this.loaded = false,
    this.demo = false,
    this.error,
  });
}

class EmployerPortalNotifier extends Notifier<EmployerPortalState> {
  @override
  EmployerPortalState build() {
    ref.watch(userProfileProvider);
    Future.microtask(refresh);
    return const EmployerPortalState();
  }

  Future<void> refresh() async {
    final configured = ref.read(backendConfiguredProvider);
    if (!configured) {
      if (AppConfig.isProduction) {
        state = const EmployerPortalState(
          loaded: true,
          demo: false,
          error: 'Backend configuration is missing.',
        );
        return;
      }
      state = EmployerPortalState(
        roster: List.of(Content.employees),
        assignments: [
          {
            'course': 'Workplace Well-being Practitioner',
            'employees': 'Tan Wei Ming, Priya Nair',
            'count': '2',
            'deadline': '30 Oct 2026',
          },
        ],
        loaded: true,
        demo: true,
      );
      return;
    }

    final repo = ref.read(portalRepositoryProvider);
    if (repo == null) {
      state = const EmployerPortalState(
        loaded: true,
        demo: false,
        error: 'Sign in with an employer account to view organisation data.',
      );
      return;
    }

    final empRes = await repo.employees();
    final assignRes = await repo.assignments();
    state = EmployerPortalState(
      roster: empRes.dataOrNull ?? const [],
      assignments: assignRes.dataOrNull ?? const [],
      loaded: true,
      demo: false,
      error: empRes.failureOrNull?.message ?? assignRes.failureOrNull?.message,
    );
  }

  Future<Result<Employee>> inviteEmployee({
    required String name,
    required String email,
    required String department,
    String role = 'Learner',
  }) async {
    final configured = ref.read(backendConfiguredProvider);
    if (!configured) {
      if (AppConfig.isProduction) {
        return const Failure(AppFailure.unconfigured());
      }
      final emp = Employee(
        id: 'demo-${DateTime.now().millisecondsSinceEpoch}',
        name: name.trim(),
        department: department.trim(),
        course: 'Not assigned',
        progress: 0,
        status: 'Invited',
        email: email.trim().toLowerCase(),
        role: role,
      );
      state = EmployerPortalState(
        roster: [...state.roster, emp],
        assignments: state.assignments,
        loaded: true,
        demo: true,
      );
      return Success(emp);
    }

    final repo = ref.read(portalRepositoryProvider);
    if (repo == null) return const Failure(AppFailure.unauthorized());
    final res = await repo.invite(
      name: name,
      email: email,
      department: department,
      role: role,
    );
    if (res.isSuccess) await refresh();
    return res;
  }

  Future<Result<void>> removeEmployee(Employee emp) async {
    final configured = ref.read(backendConfiguredProvider);
    if (!configured) {
      if (AppConfig.isProduction) {
        return const Failure(AppFailure.unconfigured());
      }
      state = EmployerPortalState(
        roster: state.roster
            .where((e) => e.email.toLowerCase() != emp.email.toLowerCase())
            .toList(),
        assignments: state.assignments,
        loaded: true,
        demo: true,
      );
      return const Success(null);
    }

    final repo = ref.read(portalRepositoryProvider);
    if (repo == null) return const Failure(AppFailure.unauthorized());
    final res = await repo.removeEmployee(emp.id);
    if (res.isSuccess) await refresh();
    return res;
  }

  Future<Result<void>> assignCourse({
    required Course course,
    required List<Employee> employees,
    required DateTime deadline,
  }) async {
    final configured = ref.read(backendConfiguredProvider);
    if (!configured) {
      if (AppConfig.isProduction) {
        return const Failure(AppFailure.unconfigured());
      }
      final item = {
        'course': course.title,
        'employees': employees.map((e) => e.name).join(', '),
        'count': '${employees.length}',
        'deadline':
            '${deadline.year}-${deadline.month.toString().padLeft(2, '0')}-${deadline.day.toString().padLeft(2, '0')}',
      };
      state = EmployerPortalState(
        roster: state.roster,
        assignments: [item, ...state.assignments],
        loaded: true,
        demo: true,
      );
      return const Success(null);
    }

    final repo = ref.read(portalRepositoryProvider);
    if (repo == null) return const Failure(AppFailure.unauthorized());
    final res = await repo.assignCourse(
      courseId: course.id,
      employeeIds: [for (final e in employees) e.id],
      deadline: deadline,
    );
    if (res.isSuccess) await refresh();
    return res;
  }
}

final employerPortalProvider =
    NotifierProvider<EmployerPortalNotifier, EmployerPortalState>(
        EmployerPortalNotifier.new);

/// Trainer portal state backed by [TrainerRepository].
class TrainerPortalState {
  final List<Map<String, dynamic>> learners;
  final List<Map<String, dynamic>> sessions;
  final bool loaded;
  final bool demo;
  final String? error;

  const TrainerPortalState({
    this.learners = const [],
    this.sessions = const [],
    this.loaded = false,
    this.demo = false,
    this.error,
  });
}

class TrainerPortalNotifier extends Notifier<TrainerPortalState> {
  @override
  TrainerPortalState build() {
    ref.watch(userProfileProvider);
    Future.microtask(refresh);
    return const TrainerPortalState();
  }

  Future<void> refresh() async {
    if (!ref.read(backendConfiguredProvider)) {
      if (AppConfig.isProduction) {
        state = const TrainerPortalState(
          loaded: true,
          demo: false,
          error: 'Backend configuration is missing.',
        );
        return;
      }
      state = TrainerPortalState(
        learners: [
          for (final e in Content.employees.take(4))
            {
              'learner_name': e.name,
              'learner_email': e.email,
              'course_title': e.course,
              'progress': e.progress / 100.0,
            },
        ],
        sessions: [
          {
            'id': 'demo-s1',
            'title': 'EQ Cohort Live Facilitation',
            'scheduled_at': '2026-12-10T09:00:00Z',
            'duration_minutes': 90,
            'status': 'scheduled',
            'courses': {'title': Content.courses.first.title},
          },
        ],
        loaded: true,
        demo: true,
      );
      return;
    }

    final repo = ref.read(trainerRepositoryProvider);
    final learnersRes = await repo.assignedLearners();
    final sessionsRes = await repo.mySessions();
    state = TrainerPortalState(
      learners: learnersRes.dataOrNull ?? const [],
      sessions: sessionsRes.dataOrNull ?? const [],
      loaded: true,
      demo: false,
      error: learnersRes.failureOrNull?.message ??
          sessionsRes.failureOrNull?.message,
    );
  }

  Future<Result<void>> createSession({
    required String courseId,
    required String title,
    required DateTime scheduledAt,
    int durationMinutes = 90,
    String? meetingUrl,
    String? notes,
  }) async {
    if (!ref.read(backendConfiguredProvider)) {
      if (AppConfig.isProduction) {
        return const Failure(AppFailure.unconfigured());
      }
      state = TrainerPortalState(
        learners: state.learners,
        sessions: [
          ...state.sessions,
          {
            'id': 'demo-${DateTime.now().millisecondsSinceEpoch}',
            'title': title,
            'scheduled_at': scheduledAt.toUtc().toIso8601String(),
            'duration_minutes': durationMinutes,
            'status': 'scheduled',
            'courses': {'title': 'Assigned programme'},
          },
        ],
        loaded: true,
        demo: true,
      );
      return const Success(null);
    }
    final res = await ref.read(trainerRepositoryProvider).createSession(
          courseId: courseId,
          title: title,
          scheduledAt: scheduledAt,
          durationMinutes: durationMinutes,
          meetingUrl: meetingUrl,
          notes: notes,
        );
    if (res.isSuccess) await refresh();
    return res;
  }
}

final trainerPortalProvider =
    NotifierProvider<TrainerPortalNotifier, TrainerPortalState>(
        TrainerPortalNotifier.new);

/// Admin portal state backed by [AdminRepository] and [ProductRepository].
class AdminPortalState {
  final List<Map<String, dynamic>> users;
  final List<Map<String, dynamic>> orders;
  final List<Map<String, dynamic>> enquiries;
  final List<Map<String, dynamic>> courses;
  final List<Product> products;
  final Map<String, dynamic> featureFlags;
  final List<Map<String, dynamic>> auditLog;
  final bool loaded;
  final bool demo;
  final String? error;

  const AdminPortalState({
    this.users = const [],
    this.orders = const [],
    this.enquiries = const [],
    this.courses = const [],
    this.products = const [],
    this.featureFlags = const {},
    this.auditLog = const [],
    this.loaded = false,
    this.demo = false,
    this.error,
  });
}

class AdminPortalNotifier extends Notifier<AdminPortalState> {
  @override
  AdminPortalState build() {
    ref.watch(userProfileProvider);
    Future.microtask(refresh);
    return const AdminPortalState();
  }

  Future<void> refresh() async {
    if (!ref.read(backendConfiguredProvider)) {
      if (AppConfig.isProduction) {
        state = const AdminPortalState(
          loaded: true,
          demo: false,
          error: 'Backend configuration is missing.',
        );
        return;
      }
      state = AdminPortalState(
        courses: [
          for (final c in Content.courses)
            {
              'id': c.id,
              'title': c.title,
              'category': c.category,
              'instructor': c.instructor,
              'duration': c.duration,
              'modules': c.modules,
              'price': c.price,
              'is_published': true,
            },
        ],
        products: List.of(Content.products),
        featureFlags: const {
          'email_notifications': true,
          'enrolment_alerts': true,
          'payments_sandbox': true,
          'realtime_enabled': true,
        },
        loaded: true,
        demo: true,
      );
      return;
    }

    final admin = ref.read(adminRepositoryProvider);
    final productsRepo = ref.read(productRepositoryProvider);

    final usersRes = await admin.users();
    final ordersRes = await admin.ordersOverview();
    final enquiriesRes = await admin.enquiriesOverview();
    final coursesRes = await admin.coursesOverview();
    final productsRes = await productsRepo.listProducts();
    final flagsRes = await admin.featureFlags();
    final auditRes = await admin.auditLog();

    state = AdminPortalState(
      users: usersRes.dataOrNull ?? const [],
      orders: ordersRes.dataOrNull ?? const [],
      enquiries: enquiriesRes.dataOrNull ?? const [],
      courses: coursesRes.dataOrNull ?? const [],
      products: productsRes.dataOrNull ?? const [],
      featureFlags: flagsRes.dataOrNull ?? const {},
      auditLog: auditRes.dataOrNull ?? const [],
      loaded: true,
      demo: false,
      error: usersRes.failureOrNull?.message ??
          ordersRes.failureOrNull?.message,
    );
  }

  Future<Result<void>> setUserRole(String userId, String role) async {
    final res = await ref.read(adminRepositoryProvider).setUserRole(userId, role);
    if (res.isSuccess) await refresh();
    return res;
  }

  Future<Result<void>> setFeatureFlag(String key, bool value) async {
    if (!ref.read(backendConfiguredProvider)) {
      if (AppConfig.isProduction) {
        return const Failure(AppFailure.unconfigured());
      }
      final next = Map<String, dynamic>.from(state.featureFlags)..[key] = value;
      state = AdminPortalState(
        users: state.users,
        orders: state.orders,
        enquiries: state.enquiries,
        courses: state.courses,
        products: state.products,
        featureFlags: next,
        auditLog: state.auditLog,
        loaded: true,
        demo: true,
      );
      return const Success(null);
    }
    final res =
        await ref.read(adminRepositoryProvider).setFeatureFlag(key, value);
    if (res.isSuccess) await refresh();
    return res;
  }

  Future<Result<void>> adjustStock(String productId, int delta) async {
    final res =
        await ref.read(productRepositoryProvider).adjustStock(productId, delta);
    if (res.isSuccess) await refresh();
    return res;
  }

  Future<Result<void>> toggleCoursePublished(
      String courseId, bool published) async {
    final res = await ref
        .read(adminRepositoryProvider)
        .setCoursePublished(courseId, published);
    if (res.isSuccess) await refresh();
    return res;
  }

  Future<Result<void>> setOrderStatus(String orderId, String status) async {
    final res =
        await ref.read(adminRepositoryProvider).setOrderStatus(orderId, status);
    if (res.isSuccess) await refresh();
    return res;
  }
}

final adminPortalProvider =
    NotifierProvider<AdminPortalNotifier, AdminPortalState>(
        AdminPortalNotifier.new);
