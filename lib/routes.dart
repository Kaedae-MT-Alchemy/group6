import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'screens/auth/login_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/commerce/cart_screen.dart';
import 'screens/commerce/checkout_screen.dart';
import 'screens/commerce/confirmation_screen.dart';
import 'screens/commerce/digital_library_screen.dart';
import 'screens/commerce/my_orders_screen.dart';
import 'screens/commerce/product_detail_screen.dart';
import 'screens/lms/certificate_screen.dart';
import 'screens/lms/course_detail_screen.dart';
import 'screens/lms/course_player_screen.dart';
import 'screens/lms/learner_dashboard_screen.dart';
import 'screens/lms/quiz_screen.dart';
import 'screens/portal/admin_portal_screen.dart';
import 'screens/portal/assign_course_screen.dart';
import 'screens/portal/employees_screen.dart';
import 'screens/portal/employer_dashboard_screen.dart';
import 'screens/portal/reports_screen.dart';
import 'screens/portal/trainer_portal_screen.dart';
import 'screens/public/about_screen.dart';
import 'screens/public/contact_screen.dart';
import 'screens/public/home_screen.dart';
import 'screens/public/insights_screen.dart';
import 'screens/public/learning_hub_screen.dart';
import 'screens/public/services_screen.dart';
import 'screens/public/store_screen.dart';
import 'state/providers.dart';
import 'widgets/app_shell.dart';

/// Routes that use the role-based portal chrome instead of the public shell.
const Set<String> portalRoutes = {
  '/dashboard',
  '/employer',
  '/employer/employees',
  '/employer/assign',
  '/employer/reports',
  '/trainer',
  '/admin',
};

/// Minimum role required to enter each guarded route family.
enum AccessRole { public, learner, trainer, employer, admin }

AccessRole accessFor(String route) {
  if (route == '/admin') return AccessRole.admin;
  if (route == '/trainer') return AccessRole.trainer;
  if (route.startsWith('/employer')) return AccessRole.employer;
  if (const {
    '/dashboard',
    '/player',
    '/quiz',
    '/certificate',
    '/orders',
    '/digital-library',
  }.contains(route)) {
    return AccessRole.learner;
  }
  return AccessRole.public;
}

/// Pure guard used by route builder and tests.
String? redirectForAccess({
  required AccessRole required,
  required bool signedIn,
  required String? role,
  required String currentRoute,
}) {
  bool allows(String? r) => switch (required) {
        AccessRole.public => true,
        AccessRole.learner =>
          r == 'learner' || r == 'employer' || r == 'trainer' || r == 'administrator',
        AccessRole.trainer =>
          r == 'trainer' || r == 'administrator',
        AccessRole.employer =>
          r == 'employer' || r == 'trainer' || r == 'administrator',
        AccessRole.admin => r == 'administrator',
      };

  if (allows(role)) return null;
  if (!signedIn) {
    return '/login?next=${Uri.encodeComponent(currentRoute)}';
  }
  // Signed in but wrong role → their home, never a privileged area.
  return switch (role) {
    'administrator' => '/admin',
    'trainer' => '/trainer',
    'employer' => '/employer',
    'learner' => '/dashboard',
    _ => '/',
  };
}

/// Riverpod-aware route builder with authorization guards.
RouteFactory createOnGenerateRoute(WidgetRef ref) {
  return (RouteSettings settings) {
    final name = settings.name ?? '/';
    final gate = ref.read(authGateProvider);
    final required = accessFor(name);

    final redirect = redirectForAccess(
      required: required,
      signedIn: gate.isSignedIn,
      role: gate.profile?.role,
      currentRoute: name,
    );

    final Widget page = redirect != null
        ? _AccessDeniedPage(
            message: required == AccessRole.learner
                ? 'Sign in to access your learner area.'
                : required == AccessRole.trainer
                    ? 'This area is for trainer and administrator accounts.'
                    : required == AccessRole.employer
                        ? 'This area is for employer and trainer accounts.'
                        : 'Administrator access required.',
            showLogin: !gate.isSignedIn,
          )
        : _buildPage(name, settings.arguments);

    return PageRouteBuilder<void>(
      settings: settings,
      transitionDuration: const Duration(milliseconds: 340),
      reverseTransitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (_, _, _) =>
          portalRoutes.contains(name) && redirect == null
              ? page
              : AppShell(route: name, child: page),
      transitionsBuilder: (_, animation, _, child) {
        final curved =
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position:
                Tween(begin: const Offset(0, 0.02), end: Offset.zero)
                    .animate(curved),
            child: child,
          ),
        );
      },
    );
  };
}

/// Back-compat entry used by existing tests (no auth → public routes only).
Route<dynamic> onGenerateRoute(RouteSettings settings) {
  final name = settings.name ?? '/';
  final required = accessFor(name);
  final Widget page = required == AccessRole.public
      ? _buildPage(name, settings.arguments)
      : _AccessDeniedPage(
          message: 'Sign in to access this area.',
          showLogin: true,
        );

  return PageRouteBuilder<void>(
    settings: settings,
    transitionDuration: const Duration(milliseconds: 340),
    reverseTransitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (_, _, _) => portalRoutes.contains(name) && required == AccessRole.public
        ? page
        : required == AccessRole.public
            ? AppShell(route: name, child: page)
            : page,
    transitionsBuilder: (_, animation, _, child) {
      final curved =
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.02), end: Offset.zero)
              .animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _AccessDeniedPage extends StatelessWidget {
  final String message;
  final bool showLogin;
  const _AccessDeniedPage({required this.message, required this.showLogin});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_outline_rounded,
                  size: 48, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 16),
              Text('Access restricted',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 20),
              if (showLogin)
                FilledButton(
                  onPressed: () =>
                      Navigator.pushNamed(context, '/login'),
                  child: const Text('Sign in'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _buildPage(String name, Object? arguments) {
  switch (name) {
    case '/':
      return const HomeScreen();
    case '/about':
      return const AboutScreen();
    case '/services':
      return const ServicesScreen();
    case '/upskilling':
      return const LearningHubScreen();
    case '/course':
      return CourseDetailScreen(course: arguments);
    case '/register':
      return const RegisterScreen();
    case '/login':
      return const LoginScreen();
    case '/dashboard':
      return const LearnerDashboardScreen();
    case '/player':
      return const CoursePlayerScreen();
    case '/quiz':
      return const QuizScreen();
    case '/certificate':
      return const CertificateScreen();
    case '/store':
      return const StoreScreen();
    case '/product':
      return ProductDetailScreen(product: arguments);
    case '/cart':
      return const CartScreen();
    case '/checkout':
      return const CheckoutScreen();
    case '/confirmation':
      return const ConfirmationScreen();
    case '/orders':
      return const MyOrdersScreen();
    case '/digital-library':
      return const DigitalLibraryScreen();
    case '/insights':
      return const InsightsScreen();
    case '/contact':
      return const ContactScreen();
    case '/employer':
      return const EmployerDashboardScreen();
    case '/employer/employees':
      return const EmployeesScreen();
    case '/employer/assign':
      return const AssignCourseScreen();
    case '/employer/reports':
      return const ReportsScreen();
    case '/trainer':
      return const TrainerPortalScreen();
    case '/admin':
      return const AdminPortalScreen();
    default:
      return const HomeScreen();
  }
}
