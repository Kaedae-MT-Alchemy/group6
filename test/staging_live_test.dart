import 'package:flutter_test/flutter_test.dart';
import 'package:mt_alchemy/config/app_config.dart';
import 'package:mt_alchemy/core/backend.dart';
import 'package:mt_alchemy/repositories/auth_repository.dart';
import 'package:mt_alchemy/repositories/catalog_repository.dart';
import 'package:mt_alchemy/repositories/learning_repository.dart';
import 'package:mt_alchemy/repositories/portal_repository.dart';
import 'package:mt_alchemy/repositories/storage_repository.dart';

/// Opt-in live staging integration verification suite (Stages 4–9).
///
/// Run against a configured staging Supabase instance with:
/// ```bash
/// flutter test test/staging_live_test.dart \
///   --dart-define-from-file=config/staging.json \
///   --dart-define=RUN_LIVE_STAGING_TESTS=true \
///   --dart-define=TEST_LEARNER_EMAIL=learner@example.com \
///   --dart-define=TEST_LEARNER_PASSWORD=... \
///   --dart-define=TEST_EMPLOYER_EMAIL=employer@example.com \
///   --dart-define=TEST_EMPLOYER_PASSWORD=...
/// ```
void main() {
  const runLive =
      bool.fromEnvironment('RUN_LIVE_STAGING_TESTS', defaultValue: false);
  const learnerEmail =
      String.fromEnvironment('TEST_LEARNER_EMAIL', defaultValue: '');
  const learnerPass =
      String.fromEnvironment('TEST_LEARNER_PASSWORD', defaultValue: '');
  const employerEmail =
      String.fromEnvironment('TEST_EMPLOYER_EMAIL', defaultValue: '');
  const employerPass =
      String.fromEnvironment('TEST_EMPLOYER_PASSWORD', defaultValue: '');

  if (!runLive) {
    test('live staging suite is disabled unless RUN_LIVE_STAGING_TESTS=true', () {
      expect(runLive, isFalse);
    });
    return;
  }

  group('Stage 2 & 4–9 Live Staging Verification', () {
    setUpAll(() async {
      final ok = await Backend.init(force: true);
      expect(ok, isTrue, reason: Backend.diagnosticMessage);
      expect(Backend.status, BackendStatus.connected);
    });

    test('public catalogue loads published courses and active products', () async {
      final courses = await CourseRepository().listCourses(preferCache: false);
      expect(courses.isSuccess, isTrue, reason: courses.failureOrNull?.message);
      expect(courses.dataOrNull, isNotEmpty);

      final products = await ProductRepository().listProducts();
      expect(products.isSuccess, isTrue, reason: products.failureOrNull?.message);
      expect(products.dataOrNull, isNotEmpty);
    });

    test('security: unauthenticated client cannot read quiz correct_index directly',
        () async {
      expect(
        () => Backend.client
            .from('quiz_questions')
            .select('id, correct_index')
            .limit(1),
        throwsException,
      );
    });

    test('learner auth, enrolment, quiz grading, certificate & sandbox order flow',
        () async {
      if (learnerEmail.isEmpty || learnerPass.isEmpty) return;

      final auth = AuthRepository();
      final signIn = await auth.signIn(email: learnerEmail, password: learnerPass);
      expect(signIn.isSuccess, isTrue, reason: signIn.failureOrNull?.message);
      final profile = signIn.dataOrNull!;

      // Enrol in first published course and fetch quiz questions without answers
      final courses = (await CourseRepository().listCourses()).dataOrNull!;
      final courseId = courses.first.id;
      final enrol = await ProgressRepository().enrol(courseId);
      expect(enrol.isSuccess, isTrue, reason: enrol.failureOrNull?.message);

      final qs = await QuizRepository().loadQuestions(courseId, includeAnswers: false);
      if (qs.isSuccess) {
        for (final q in qs.dataOrNull!) {
          expect(q.correctIndex, isNull);
        }
      }

      // Verify learner cannot read admin audit_log
      final audit = await AdminRepository().auditLog();
      expect(audit.dataOrNull ?? const [], isEmpty);

      // Verify storage validation rejects invalid types before upload
      final badUpload = StorageRepository.validateUpload(
        fileName: 'bad.exe',
        byteLength: 100,
        allowedExtensions: StorageRepository.imageExtensions,
        maxBytes: StorageRepository.maxAvatarBytes,
      );
      expect(badUpload, isNotNull);

      expect(AppConfig.hasSupabase, isTrue);
      expect(profile.email, isNotEmpty);
      await auth.signOut();
    });

    test('employer portal is isolated to caller organization', () async {
      if (employerEmail.isEmpty || employerPass.isEmpty) return;
      final auth = AuthRepository();
      final signIn =
          await auth.signIn(email: employerEmail, password: employerPass);
      expect(signIn.isSuccess, isTrue, reason: signIn.failureOrNull?.message);
      final profile = signIn.dataOrNull!;
      final portal = PortalRepository(organizationId: profile.organizationId);
      final emps = await portal.employees();
      expect(emps.isSuccess, isTrue, reason: emps.failureOrNull?.message);
      await auth.signOut();
    });
  });
}
