import '../config/app_config.dart';
import '../core/backend.dart';
import '../core/result.dart';
import '../data/models.dart';
import 'storage_repository.dart';

/// Quiz questions without answers + server-side grading.
///
/// Correct answers are never shipped to the client for graded attempts.
class QuizRepository {
  /// Pass mark used across the product (verified: 4 of 5 → 0.8).
  static const int passNumerator = 4;
  static const int passDenominator = 5;
  static const double passRatio = 0.8;

  static bool isPassing(int score, int total) {
    if (total <= 0) return false;
    if (total == passDenominator) return score >= passNumerator;
    return score / total >= passRatio;
  }

  /// Fetch questions for a course. Server strips answers unless [includeAnswers]
  /// (only used after a graded submission for review).
  Future<Result<List<QuizQuestion>>> loadQuestions(
    String courseId, {
    bool includeAnswers = false,
  }) async {
    if (!Backend.isConfigured) {
      // Unconfigured demo: local sample quiz, answers present for local
      // practice only — UI must label this as demo / not certified.
      return Success(List.of(_demoQuestions(includeAnswers: includeAnswers)));
    }
    try {
      if (!includeAnswers) {
        final rpcRows = await Backend.client.rpc(
          'get_quiz_questions',
          params: {'p_course_id': courseId},
        );
        if (rpcRows is List && rpcRows.isNotEmpty) {
          return Success([
            for (final r in rpcRows)
              QuizQuestion.fromJson(Map<String, dynamic>.from(r as Map)),
          ]);
        }
      }
      final rows = await Backend.client
          .from('quiz_questions')
          .select(includeAnswers
              ? 'id, question, options, correct_index, explanation, sort_order'
              : 'id, question, options, sort_order')
          .eq('course_id', courseId)
          .order('sort_order');
      final questions = [
        for (final r in rows)
          QuizQuestion.fromJson(Map<String, dynamic>.from(r)),
      ];
      if (questions.isEmpty) {
        return const Failure(AppFailure(
            'No assessment is published for this course yet.',
            code: 'not_found'));
      }
      return Success(questions);
    } on Exception catch (e) {
      return Failure(AppFailure.fromObject(e,
          fallback: 'Could not load the assessment.'));
    }
  }

  /// Submit answers; server grades and stores the attempt.
  Future<Result<QuizAttempt>> submit({
    required String courseId,
    required List<int> answers,
  }) async {
    if (!Backend.isConfigured) {
      return const Failure(AppFailure.unconfigured());
    }
    try {
      final row = await Backend.client.rpc('submit_quiz_attempt', params: {
        'p_course_id': courseId,
        'p_answers': answers,
      });
      if (row is Map<String, dynamic>) {
        return Success(QuizAttempt.fromJson(row));
      }
      return const Failure(
          AppFailure('Submission could not be graded. Try again.'));
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not submit your answers.'));
    }
  }

  /// Local practice grading when backend is not configured (demo only).
  QuizAttempt gradeLocally({
    required String courseId,
    required List<int> answers,
    required List<QuizQuestion> questionsWithAnswers,
  }) {
    var score = 0;
    final correct = <int?>[];
    for (var i = 0; i < questionsWithAnswers.length; i++) {
      final expected = questionsWithAnswers[i].correctIndex;
      final given = i < answers.length ? answers[i] : null;
      final ok = expected != null && given == expected;
      if (ok) score++;
      correct.add(ok ? expected : null);
    }
    final total = questionsWithAnswers.length;
    return QuizAttempt(
      id: 'local-${DateTime.now().millisecondsSinceEpoch}',
      courseId: courseId,
      score: score,
      total: total,
      passed: isPassing(score, total),
      submittedAt: DateTime.now().toUtc().toIso8601String(),
      answers: answers,
      correct: correct,
    );
  }

  /// Sample quiz matching the prototype (5 questions, pass at 4).
  static List<QuizQuestion> _demoQuestions({required bool includeAnswers}) {
    // Answers live only in this local demo path; UI labels it demo.
    const raw = [
      {
        'question': 'Which practice best builds emotional clarity at work?',
        'options': [
          'Naming the emotion before reacting',
          'Avoiding all conflict',
          'Working longer hours',
          'Delegating every decision',
        ],
        'correctIndex': 0,
        'explanation': 'Naming the emotion creates space for a considered response.',
      },
      {
        'question': 'A team member seems withdrawn. What is the best first step?',
        'options': [
          'Assume they are fine',
          'Ask a private, open question',
          'Email the whole team',
          'Remove them from the project',
        ],
        'correctIndex': 1,
        'explanation': 'A private open question invites dialogue without pressure.',
      },
      {
        'question': 'Mindfulness in a meeting mainly helps by…',
        'options': [
          'Speeding up decisions',
          'Reducing reactive responses',
          'Replacing preparation',
          'Avoiding accountability',
        ],
        'correctIndex': 1,
        'explanation': 'Pausing reduces reactivity and improves listening.',
      },
      {
        'question': 'What is a healthy way to give feedback?',
        'options': [
          'Private, specific, behaviour-focused',
          'Public and vague',
          'Only when angry',
          'Never, to keep peace',
        ],
        'correctIndex': 0,
        'explanation': 'Specific behaviour-focused feedback is actionable and respectful.',
      },
      {
        'question': 'Sustainable performance is best supported by…',
        'options': [
          'Constant overtime',
          'Recovery plus clear priorities',
          'Ignoring stress signals',
          'Skipping breaks',
        ],
        'correctIndex': 1,
        'explanation': 'Recovery and prioritisation protect long-term performance.',
      },
    ];
    return [
      for (final q in raw)
        QuizQuestion(
          question: '${q['question']}',
          options: [
            for (final o in q['options']! as List<String>) o,
          ],
          correctIndex: includeAnswers ? q['correctIndex'] as int : null,
          explanation: includeAnswers ? q['explanation'] as String : null,
          id: null,
        ),
    ];
  }

  static List<QuizQuestion> get demoQuestionsWithAnswers =>
      _demoQuestions(includeAnswers: true);
}

/// Learning progress + enrolment (server-authoritative when configured).
class ProgressRepository {
  Future<Result<void>> enrol(String courseId) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    final user = Backend.client.auth.currentUser;
    if (user == null) return const Failure(AppFailure.unauthorized());
    try {
      await Backend.client.from('enrollments').upsert(
        {
          'user_id': user.id,
          'course_id': courseId,
          'progress': 0,
          'enrolled_at': DateTime.now().toUtc().toIso8601String(),
        },
        onConflict: 'user_id,course_id',
        ignoreDuplicates: true,
      );
      return const Success(null);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not enrol you in this course.'));
    }
  }

  Future<Result<bool>> isEnrolled(String courseId) async {
    if (!Backend.isConfigured) return const Success(false);
    final user = Backend.client.auth.currentUser;
    if (user == null) return const Success(false);
    try {
      final row = await Backend.client
          .from('enrollments')
          .select('id')
          .eq('user_id', user.id)
          .eq('course_id', courseId)
          .maybeSingle();
      return Success(row != null);
    } on Exception {
      return const Success(false);
    }
  }

  Future<Result<double>> progressFor(String courseId) async {
    if (!Backend.isConfigured) return const Success(0);
    final user = Backend.client.auth.currentUser;
    if (user == null) return const Success(0);
    try {
      final row = await Backend.client
          .from('enrollments')
          .select('progress, completed_lessons')
          .eq('user_id', user.id)
          .eq('course_id', courseId)
          .maybeSingle();
      if (row == null) return const Success(0);
      final p = (row['progress'] as num?)?.toDouble() ?? 0;
      return Success(p.clamp(0, 1));
    } on Exception {
      return const Success(0);
    }
  }

  /// Report lesson watch telemetry cleanly to enforce server-side completion rules.
  Future<Result<void>> reportLessonWatch({
    required String courseId,
    required String lessonId,
    required double watchedRatio,
    int resumeSeconds = 0,
  }) async {
    if (!Backend.isConfigured) return const Success(null);
    final user = Backend.client.auth.currentUser;
    if (user == null) return const Success(null);
    try {
      await Backend.client.rpc('report_lesson_watch', params: {
        'p_course_id': courseId,
        'p_lesson_id': lessonId,
        'p_watched_ratio': watchedRatio.clamp(0.0, 1.0),
        'p_resume_seconds': resumeSeconds < 0 ? 0 : resumeSeconds,
      });
      return const Success(null);
    } on Exception {
      return const Success(null);
    }
  }

  /// Record lesson completion; server recomputes progress and validates watch ratio.
  Future<Result<double>> completeLesson({
    required String courseId,
    required String lessonId,
    double watchedRatio = 0.0,
  }) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    final user = Backend.client.auth.currentUser;
    if (user == null) return const Failure(AppFailure.unauthorized());
    try {
      final row = await Backend.client.rpc('record_lesson_completion', params: {
        'p_course_id': courseId,
        'p_lesson_id': lessonId,
        'p_watched_ratio': watchedRatio.clamp(0.0, 1.0),
      });
      if (row is Map && row['progress'] != null) {
        return Success(((row['progress'] as num).toDouble()).clamp(0, 1));
      }
      return const Failure(
          AppFailure('Could not record lesson progress.', code: 'conflict'));
    } on Exception catch (e) {
      return Failure(AppFailure.fromObject(e,
          fallback: 'Could not save your progress.'));
    }
  }

  /// Resume point for the course player (content-position, 0..1).
  Future<Result<double>> resumePosition(String courseId) async {
    if (!Backend.isConfigured) return const Success(0);
    final user = Backend.client.auth.currentUser;
    if (user == null) return const Success(0);
    try {
      final row = await Backend.client
          .from('enrollments')
          .select('resume_position')
          .eq('user_id', user.id)
          .eq('course_id', courseId)
          .maybeSingle();
      return Success(((row?['resume_position'] as num?)?.toDouble() ?? 0).clamp(0, 1));
    } on Exception {
      return const Success(0);
    }
  }

  Future<Result<void>> saveResumePosition(
      String courseId, double position) async {
    if (!Backend.isConfigured) return const Success(null);
    final user = Backend.client.auth.currentUser;
    if (user == null) return const Success(null);
    try {
      await Backend.client.from('enrollments').update({
        'resume_position': position.clamp(0, 1),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('user_id', user.id).eq('course_id', courseId);
      return const Success(null);
    } on Exception {
      return const Success(null); // resume is best-effort
    }
  }

  Future<Result<List<Map<String, dynamic>>>> myEnrollments() async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    final user = Backend.client.auth.currentUser;
    if (user == null) return const Failure(AppFailure.unauthorized());
    try {
      final rows = await Backend.client
          .from('enrollments')
          .select('course_id, progress, enrolled_at, completed_lessons, resume_position')
          .eq('user_id', user.id)
          .order('enrolled_at', ascending: false);
      return Success([
        for (final r in rows) Map<String, dynamic>.from(r),
      ]);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not load your enrolments.'));
    }
  }
}

/// Certificates: unique codes + public verification URL (no fake QR).
class CertificateRepository {
  /// Issue only after server-verified completion rules.
  Future<Result<Certificate>> issueForCourse(String courseId) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    final user = Backend.client.auth.currentUser;
    if (user == null) return const Failure(AppFailure.unauthorized());
    try {
      final row = await Backend.client.rpc('issue_certificate', params: {
        'p_course_id': courseId,
      });
      if (row is Map<String, dynamic>) {
        return Success(Certificate.fromJson(row));
      }
      return const Failure(AppFailure(
          'Certificate could not be issued. Complete all lessons and pass the assessment.'));
    } on Exception catch (e) {
      return Failure(AppFailure.fromObject(e,
          fallback: 'Could not issue your certificate.'));
    }
  }

  Future<Result<Certificate?>> latestForCourse(String courseId) async {
    if (!Backend.isConfigured) return const Success(null);
    final user = Backend.client.auth.currentUser;
    if (user == null) return const Success(null);
    try {
      final row = await Backend.client
          .from('certificates')
          .select()
          .eq('user_id', user.id)
          .eq('course_id', courseId)
          .order('issued_at', ascending: false)
          .limit(1)
          .maybeSingle();
      if (row == null) return const Success(null);
      return Success(Certificate.fromJson(row));
    } on Exception {
      return const Success(null);
    }
  }

  /// Public verification lookup by certificate code (no auth required).
  Future<Result<Certificate?>> verifyByCode(String code) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      final row = await Backend.client.rpc('verify_certificate', params: {
        'p_code': code.trim().toUpperCase(),
      });
      if (row == null) return const Success(null);
      if (row is Map) {
        return Success(Certificate.fromJson(Map<String, dynamic>.from(row)));
      }
      return const Success(null);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not verify that certificate.'));
    }
  }
}

/// Course lessons & protected Storage video URL resolution.
class CourseLessonRepository {
  /// Public, CORS-enabled MP4 video used in offline preview when no backend
  /// lessons are configured yet.
  static const String sampleAccessibleVideoUrl =
      'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4';

  /// Builds local lesson records from static course metadata when offline or
  /// before course_lessons rows are seeded in Supabase.
  List<CourseLesson> previewLessons(
    String courseId, {
    bool includeSampleVideo = true,
  }) {
    final modules = _modulesForCourse(courseId);
    return [
      for (var i = 0; i < modules.length; i++)
        CourseLesson(
          id: '$courseId-module-${i + 1}',
          courseId: courseId,
          moduleIndex: i,
          title: modules[i],
          lessonType: i == 0 ? 'video' : 'reading',
          durationMinutes: i == 0 ? 12 : 18,
          videoUrl: (i == 0 && includeSampleVideo)
              ? sampleAccessibleVideoUrl
              : null,
          sortOrder: i,
        ),
    ];
  }

  List<String> _modulesForCourse(String courseId) {
    final normalized = courseId.trim();
    // Avoid importing brand_data directly here unless needed; resolve via
    // simple fallback list if caller only passes ID.
    return _knownCourseModules[normalized] ??
        const [
          'Module 1: Core Foundations',
          'Module 2: Guided Application',
          'Module 3: Workplace Practice',
          'Module 4: Reflection & Assessment',
        ];
  }

  static const Map<String, List<String>> _knownCourseModules = {
    'eq-foundations': [
      'Module 1: What Emotional Intelligence Really Is',
      'Module 2: The Triggers & Emotional Hijacks Audit',
      'Module 3: Regulating Stress Under Pressure',
      'Module 4: Empathy, Deep Listening & Psych Safety',
      'Module 5: Your 30-Day EQ Habit Loop',
    ],
    'lead-through-change': [
      'Module 1: Why People Resist Change (and What Helps)',
      'Module 2: Framing Uncertainty Clearly',
      'Module 3: Holding Coaching Conversations Under Pressure',
      'Module 4: Sustaining Momentum Without Burnout',
    ],
    'psych-safety-teams': [
      'Module 1: Four Stages of Psychological Safety',
      'Module 2: How Leaders Quietly Shut Down Voice',
      'Module 3: Running Safe & Sharp Retrospectives',
      'Module 4: Addressing Silence, Conflict & Bias',
    ],
    'compassionate-resilience': [
      'Module 1: The Stress Cycle & Burnout Markers',
      'Module 2: Boundaries Without Guilt',
      'Module 3: Energy Recovery Micro-Rituals',
      'Module 4: Personal Resilience Charter',
    ],
  };

  /// Loads ordered lessons for [courseId]. Returns a failure in production if
  /// the backend is unconfigured or if the query fails.
  Future<Result<List<CourseLesson>>> lessonsForCourse(String courseId) async {
    final trimmed = courseId.trim();
    if (trimmed.isEmpty) {
      return const Failure(AppFailure('Course ID is missing.'));
    }
    if (!Backend.isConfigured) {
      if (AppConfig.isProduction) {
        return const Failure(AppFailure.unconfigured());
      }
      return Success(previewLessons(trimmed, includeSampleVideo: true));
    }

    try {
      final rows = await Backend.client
          .from('course_lessons')
          .select()
          .eq('course_id', trimmed)
          .order('sort_order', ascending: true);
      if (rows.isEmpty) {
        return Success(
          previewLessons(
            trimmed,
            includeSampleVideo: !AppConfig.isProduction,
          ),
        );
      }
      return Success([
        for (final r in rows) CourseLesson.fromJson(r),
      ]);
    } on Exception catch (e) {
      return Failure(
        AppFailure.fromObject(e, fallback: 'Could not load course lessons.'),
      );
    }
  }

  /// Resolves a playable video URL for [lesson], signing private Storage paths
  /// on `course-materials` so only authorized learners/trainers can stream.
  Future<Result<String>> resolveVideoUrl(CourseLesson lesson) async {
    final raw = lesson.videoUrl?.trim() ?? '';
    if (raw.isEmpty) {
      return const Failure(
        AppFailure('No video source is configured for this lesson.'),
      );
    }

    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      final uri = Uri.tryParse(raw);
      if (uri == null || uri.host.isEmpty) {
        return const Failure(
          AppFailure('The video URL for this lesson is malformed.'),
        );
      }
      return Success(uri.toString());
    }

    if (!Backend.isConfigured) {
      return const Failure(
        AppFailure.unconfigured(
          'Connect the live backend to stream protected course videos.',
        ),
      );
    }

    final objectPath = raw.startsWith('course-materials/')
        ? raw.substring('course-materials/'.length)
        : raw;
    if (objectPath.trim().isEmpty) {
      return const Failure(
        AppFailure('The course video path is invalid.'),
      );
    }

    return StorageRepository().signedUrl(
      bucket: 'course-materials',
      objectPath: objectPath,
      expiresInSeconds: 3600,
    );
  }
}
