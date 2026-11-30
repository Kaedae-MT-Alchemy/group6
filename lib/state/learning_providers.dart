import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/result.dart';
import '../data/models.dart';
import '../repositories/learning_repository.dart';
import 'providers.dart';

/// Enrolment + progress for the signed-in learner (or demo fallback).
class EnrolmentState {
  final Map<String, double> progressByCourse;
  final Set<String> enrolled;
  final bool loaded;
  final bool demo;

  const EnrolmentState({
    this.progressByCourse = const {},
    this.enrolled = const {},
    this.loaded = false,
    this.demo = false,
  });

  bool isEnrolled(String id) => enrolled.contains(id);
  double progressOf(String id) => progressByCourse[id] ?? 0;
}

class EnrolmentNotifier extends Notifier<EnrolmentState> {
  @override
  EnrolmentState build() {
    Future.microtask(_load);
    return const EnrolmentState();
  }

  Future<void> _load() async {
    final configured = ref.read(backendConfiguredProvider);
    if (!configured) {
      // Demo enrolments clearly labelled — not real entitlements.
      state = const EnrolmentState(
        enrolled: {'eq-101'},
        progressByCourse: {'eq-101': 0.65},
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
        enrolled: state.enrolled,
        loaded: true,
        demo: state.demo,
      );
      return;
    }
    final enrolled = <String>{};
    final progress = <String, double>{};
    for (final r in rows) {
      final id = '${r['course_id']}';
      enrolled.add(id);
      progress[id] = ((r['progress'] as num?)?.toDouble() ?? 0).clamp(0, 1);
    }
    state = EnrolmentState(
      enrolled: enrolled,
      progressByCourse: progress,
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
      String courseId, String lessonId) async {
    final result = await ref
        .read(progressRepositoryProvider)
        .completeLesson(courseId: courseId, lessonId: lessonId);
    final p = result.dataOrNull;
    if (p != null) {
      final enrolled = Set<String>.from(state.enrolled)..add(courseId);
      final progress = Map<String, double>.from(state.progressByCourse)
        ..[courseId] = p;
      state = EnrolmentState(
        enrolled: enrolled,
        progressByCourse: progress,
        loaded: true,
        demo: state.demo,
      );
    }
    return result;
  }
}

final enrolmentProvider =
    NotifierProvider<EnrolmentNotifier, EnrolmentState>(EnrolmentNotifier.new);

/// Orders for the signed-in user (empty + demo flag when unconfigured).
class OrdersState {
  final List<Order> orders;
  final bool loaded;
  final bool demo;

  const OrdersState({this.orders = const [], this.loaded = false, this.demo = false});
}

class OrdersNotifier extends Notifier<OrdersState> {
  @override
  OrdersState build() {
    Future.microtask(refresh);
    return const OrdersState();
  }

  Future<void> refresh() async {
    final configured = ref.read(backendConfiguredProvider);
    if (!configured) {
      state = const OrdersState(loaded: true, demo: true);
      return;
    }
    final result = await ref.read(orderRepositoryProvider).myOrders();
    final list = result.dataOrNull;
    state = OrdersState(
      orders: list ?? const [],
      loaded: true,
      demo: false,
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

  const LibraryState({this.items = const [], this.loaded = false, this.demo = false});
}

class LibraryNotifier extends Notifier<LibraryState> {
  @override
  LibraryState build() {
    Future.microtask(refresh);
    return const LibraryState();
  }

  Future<void> refresh() async {
    if (!ref.read(backendConfiguredProvider)) {
      state = const LibraryState(loaded: true, demo: true);
      return;
    }
    final result =
        await ref.read(digitalLibraryRepositoryProvider).myEntitlements();
    state = LibraryState(
      items: result.dataOrNull ?? const [],
      loaded: true,
      demo: false,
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
        answers: [
          for (final a in state.answers) a ?? -1,
        ],
        questionsWithAnswers: state.questions,
      );
      state = _copy(submitted: true, attempt: attempt);
      if (attempt.passed) {
        // Demo path: mark progress locally via enrolment provider.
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
    state = _copy(submitted: true, attempt: attempt, answers: [
      for (final a in state.answers) a ?? -1,
    ]);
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
