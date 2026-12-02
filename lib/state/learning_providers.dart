import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../core/result.dart';
import '../data/brand_data.dart';
import '../data/models.dart';
import '../repositories/learning_repository.dart';
import 'providers.dart';

/// Currently selected course ID across Learner Dashboard, Player, Quiz & Certificate.
class ActiveCourseNotifier extends Notifier<String> {
  @override
  String build() => Content.courses.first.id;

  void select(String courseId) {
    if (courseId.isNotEmpty) state = courseId;
  }
}

final activeCourseIdProvider =
    NotifierProvider<ActiveCourseNotifier, String>(ActiveCourseNotifier.new);

/// Enrolment + progress + completed lessons for the signed-in learner.
class EnrolmentState {
  final Map<String, double> progressByCourse;
  final Map<String, Set<String>> completedLessonsByCourse;
  final Set<String> enrolled;
  final bool loaded;
  final bool demo;
  final String? error;

  const EnrolmentState({
    this.progressByCourse = const {},
    this.completedLessonsByCourse = const {},
    this.enrolled = const {},
    this.loaded = false,
    this.demo = false,
    this.error,
  });

  bool isEnrolled(String id) => enrolled.contains(id);
  double progressOf(String id) => progressByCourse[id] ?? 0;
  Set<String> completedLessonsOf(String id) =>
      completedLessonsByCourse[id] ?? const {};
  int get totalCompletedLessons => completedLessonsByCourse.values
      .fold(0, (sum, set) => sum + set.length);
  int get completedCoursesCount =>
      progressByCourse.values.where((p) => p >= 0.99).length;
}

class EnrolmentNotifier extends Notifier<EnrolmentState> {
  @override
  EnrolmentState build() {
    ref.watch(currentUserProvider);
    Future.microtask(_load);
    return const EnrolmentState();
  }

  Future<void> refresh() => _load();

  Future<void> _load() async {
    final configured = ref.read(backendConfiguredProvider);
    if (!configured) {
      if (AppConfig.isProduction) {
        state = const EnrolmentState(
          loaded: true,
          demo: false,
          error: 'Backend configuration is missing.',
        );
        return;
      }
      // Non-production preview fallback clearly flagged as demo.
      state = const EnrolmentState(
        enrolled: {'eq-101'},
        progressByCourse: {'eq-101': 0.65},
        completedLessonsByCourse: {
          'eq-101': {'l1', 'l2'}
        },
        loaded: true,
        demo: true,
      );
      return;
    }
    final result = await ref.read(progressRepositoryProvider).myEnrollments();
    final rows = result.dataOrNull;
    if (rows == null) {
      state = EnrolmentState(
        progressByCourse: state.progressByCourse,
        completedLessonsByCourse: state.completedLessonsByCourse,
        enrolled: state.enrolled,
        loaded: true,
        demo: false,
        error: result.failureOrNull?.message,
      );
      return;
    }
    final enrolled = <String>{};
    final progress = <String, double>{};
    final completed = <String, Set<String>>{};
    for (final r in rows) {
      final id = '${r['course_id']}';
      enrolled.add(id);
      progress[id] = ((r['progress'] as num?)?.toDouble() ?? 0).clamp(0, 1);
      final rawLessons = (r['completed_lessons'] as List?) ?? const [];
      completed[id] = {for (final l in rawLessons) '$l'};
    }
    state = EnrolmentState(
      enrolled: enrolled,
      progressByCourse: progress,
      completedLessonsByCourse: completed,
      loaded: true,
      demo: false,
    );
  }

  Future<Result<void>> enrol(String courseId) async {
    final result = await ref.read(progressRepositoryProvider).enrol(courseId);
    if (result is Success<void>) {
      await _load();
    }
    return result;
  }

  Future<Result<double>> completeLesson(
    String courseId,
    String lessonId, {
    double watchedRatio = 1.0,
  }) async {
    if (!ref.read(backendConfiguredProvider)) {
      if (AppConfig.isProduction) {
        return const Failure(AppFailure.unconfigured());
      }
      final existing = Set<String>.from(state.completedLessonsOf(courseId))
        ..add(lessonId);
      final nextProgress = (existing.length / 5).clamp(0.0, 1.0);
      state = EnrolmentState(
        enrolled: Set<String>.from(state.enrolled)..add(courseId),
        progressByCourse: Map<String, double>.from(state.progressByCourse)
          ..[courseId] = nextProgress,
        completedLessonsByCourse:
            Map<String, Set<String>>.from(state.completedLessonsByCourse)
              ..[courseId] = existing,
        loaded: true,
        demo: true,
      );
      return Success(nextProgress);
    }

    final result = await ref.read(progressRepositoryProvider).completeLesson(
          courseId: courseId,
          lessonId: lessonId,
          watchedRatio: watchedRatio,
        );
    final p = result.dataOrNull;
    if (p != null) {
      final enrolled = Set<String>.from(state.enrolled)..add(courseId);
      final progress = Map<String, double>.from(state.progressByCourse)
        ..[courseId] = p;
      final lessons =
          Map<String, Set<String>>.from(state.completedLessonsByCourse);
      lessons[courseId] = Set<String>.from(lessons[courseId] ?? const {})
        ..add(lessonId);
      state = EnrolmentState(
        enrolled: enrolled,
        progressByCourse: progress,
        completedLessonsByCourse: lessons,
        loaded: true,
        demo: false,
      );
    }
    return result;
  }
}

final enrolmentProvider =
    NotifierProvider<EnrolmentNotifier, EnrolmentState>(EnrolmentNotifier.new);

/// Orders for the signed-in user.
class OrdersState {
  final List<Order> orders;
  final bool loaded;
  final bool demo;
  final String? error;

  const OrdersState({
    this.orders = const [],
    this.loaded = false,
    this.demo = false,
    this.error,
  });
}

class OrdersNotifier extends Notifier<OrdersState> {
  @override
  OrdersState build() {
    ref.watch(currentUserProvider);
    Future.microtask(refresh);
    return const OrdersState();
  }

  Future<void> refresh() async {
    final configured = ref.read(backendConfiguredProvider);
    if (!configured) {
      state = OrdersState(loaded: true, demo: !AppConfig.isProduction);
      return;
    }
    final result = await ref.read(orderRepositoryProvider).myOrders();
    state = OrdersState(
      orders: result.dataOrNull ?? const [],
      loaded: true,
      demo: false,
      error: result.failureOrNull?.message,
    );
  }
}

final ordersProvider =
    NotifierProvider<OrdersNotifier, OrdersState>(OrdersNotifier.new);

/// Digital library entitlements.
class LibraryState {
  final List<Map<String, dynamic>> items;
  final bool loaded;
  final bool demo;
  final String? error;

  const LibraryState({
    this.items = const [],
    this.loaded = false,
    this.demo = false,
    this.error,
  });
}

class LibraryNotifier extends Notifier<LibraryState> {
  @override
  LibraryState build() {
    ref.watch(currentUserProvider);
    Future.microtask(refresh);
    return const LibraryState();
  }

  Future<void> refresh() async {
    if (!ref.read(backendConfiguredProvider)) {
      state = LibraryState(loaded: true, demo: !AppConfig.isProduction);
      return;
    }
    final result =
        await ref.read(digitalLibraryRepositoryProvider).myEntitlements();
    state = LibraryState(
      items: result.dataOrNull ?? const [],
      loaded: true,
      demo: false,
      error: result.failureOrNull?.message,
    );
  }

  Future<Result<String>> download(String entitlementId) =>
      ref.read(digitalLibraryRepositoryProvider).signedDownloadUrl(entitlementId);
}

final libraryProvider =
    NotifierProvider<LibraryNotifier, LibraryState>(LibraryNotifier.new);

/// Quiz session state (questions without answers when server-graded).
class QuizSession {
  final String courseId;
  final List<QuizQuestion> questions;
  final List<int?> answers;
  final int index;
  final bool submitted;
  final QuizAttempt? attempt;
  final bool demoGrading;
  final bool loading;
  final String? error;

  const QuizSession({
    required this.courseId,
    this.questions = const [],
    this.answers = const [],
    this.index = 0,
    this.submitted = false,
    this.attempt,
    this.demoGrading = false,
    this.loading = false,
    this.error,
  });

  QuizQuestion? get current =>
      index >= 0 && index < questions.length ? questions[index] : null;

  int get score {
    if (attempt != null) return attempt!.score;
    var s = 0;
    for (var i = 0; i < questions.length && i < answers.length; i++) {
      if (questions[i].correctIndex != null &&
          answers[i] == questions[i].correctIndex) {
        s++;
      }
    }
    return s;
  }

  bool get passed =>
      attempt?.passed ?? QuizRepository.isPassing(score, questions.length);
}

class QuizNotifier extends Notifier<QuizSession> {
  @override
  QuizSession build() => const QuizSession(courseId: '');

  Future<void> load(String courseId) async {
    state = QuizSession(courseId: courseId, loading: true);
    final configured = ref.read(backendConfiguredProvider);
    if (!configured && AppConfig.isProduction) {
      state = QuizSession(
        courseId: courseId,
        error: 'Assessments require a configured backend.',
        loading: false,
      );
      return;
    }
    final repo = ref.read(quizRepositoryProvider);
    final result = await repo.loadQuestions(courseId,
        includeAnswers: !configured);
    final questions = result.dataOrNull;
    if (questions == null) {
      state = QuizSession(
        courseId: courseId,
        error: result.failureOrNull?.message ?? 'Could not load the assessment.',
        loading: false,
      );
      return;
    }
    state = QuizSession(
      courseId: courseId,
      questions: questions,
      answers: List.filled(questions.length, null),
      loading: false,
      demoGrading: !configured,
    );
  }

  void select(int answerIndex) {
    final answers = List<int?>.from(state.answers);
    if (state.index < answers.length) answers[state.index] = answerIndex;
    state = QuizSession(
      courseId: state.courseId,
      questions: state.questions,
      answers: answers,
      index: state.index,
      submitted: state.submitted,
      attempt: state.attempt,
      demoGrading: state.demoGrading,
      loading: state.loading,
      error: state.error,
    );
  }

  Future<void> next() async {
    final last = state.index >= state.questions.length - 1;
    if (!last) {
      state = _copy(index: state.index + 1);
      return;
    }
    await _submit();
  }

  void previous() {
    if (state.index > 0) {
      state = _copy(index: state.index - 1);
    }
  }

  Future<void> _submit() async {
    final answers = [
      for (final a in state.answers) a ?? -1,
    ];
    final repo = ref.read(quizRepositoryProvider);
    if (state.demoGrading) {
      final attempt = repo.gradeLocally(
        courseId: state.courseId,
        answers: answers,
        questionsWithAnswers: state.questions,
      );
      state = _copy(submitted: true, attempt: attempt);
      if (attempt.passed) {
        await ref
            .read(enrolmentProvider.notifier)
            .completeLesson(state.courseId, 'quiz');
      }
      return;
    }
    final result = await repo.submit(courseId: state.courseId, answers: answers);
    final attempt = result.dataOrNull;
    if (attempt == null) {
      state = _copy(
        error: result.failureOrNull?.message ?? 'Submission failed.',
      );
      return;
    }
    state = _copy(submitted: true, attempt: attempt, answers: answers);
    if (attempt.passed) {
      await ref
          .read(enrolmentProvider.notifier)
          .completeLesson(state.courseId, 'quiz');
    }
  }

  void retake() {
    state = QuizSession(
      courseId: state.courseId,
      questions: state.questions,
      answers: List.filled(state.questions.length, null),
      demoGrading: state.demoGrading,
    );
  }

  QuizSession _copy({
    int? index,
    bool? submitted,
    QuizAttempt? attempt,
    bool? loading,
    String? error,
    List<int?>? answers,
  }) =>
      QuizSession(
        courseId: state.courseId,
        questions: state.questions,
        answers: answers ?? state.answers,
        index: index ?? state.index,
        submitted: submitted ?? state.submitted,
        attempt: attempt ?? state.attempt,
        demoGrading: state.demoGrading,
        loading: loading ?? state.loading,
        error: error,
      );
}

final quizProvider = NotifierProvider<QuizNotifier, QuizSession>(QuizNotifier.new);

/// Pass threshold re-exported for UI.
const quizPassNumerator = QuizRepository.passNumerator;
const quizPassDenominator = QuizRepository.passDenominator;
