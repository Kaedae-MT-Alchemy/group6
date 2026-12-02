import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mt_alchemy/data/models.dart';
import 'package:mt_alchemy/repositories/ai_assistant_repository.dart';
import 'package:mt_alchemy/repositories/learning_repository.dart';
import 'package:mt_alchemy/repositories/order_repository.dart';
import 'package:mt_alchemy/repositories/storage_repository.dart';
import 'package:mt_alchemy/screens/commerce/digital_library_screen.dart';
import 'package:mt_alchemy/state/assistant_provider.dart';
import 'package:mt_alchemy/state/providers.dart';
import 'package:mt_alchemy/widgets/ai_assistant_sheet.dart';
import 'package:mt_alchemy/widgets/app_shell.dart';
import 'package:mt_alchemy/widgets/course_video_player.dart';

class _TestCartRepository extends CartRepository {
  _TestCartRepository() : super(cache: null);
  @override
  Future<List<CartLine>> load(List<Product> catalogue) async => const [];
  @override
  Future<void> save(List<CartLine> lines) async {}
  @override
  Future<void> clear() async {}
}

void main() {
  group('CourseLessonRepository', () {
    final repo = CourseLessonRepository();

    test('previewLessons provides playable sample video for module 1', () {
      final lessons = repo.previewLessons('eq-foundations');
      expect(lessons, isNotEmpty);
      expect(lessons.first.isVideo, isTrue);
      expect(
        lessons.first.videoUrl,
        CourseLessonRepository.sampleAccessibleVideoUrl,
      );
    });

    test('resolveVideoUrl validates missing, malformed, http, and private paths',
        () async {
      const missing = CourseLesson(
        id: 'l1',
        courseId: 'c1',
        moduleIndex: 0,
        title: 'Lesson 1',
        lessonType: 'video',
        durationMinutes: 10,
      );
      expect((await repo.resolveVideoUrl(missing)).isFailure, isTrue);

      const malformed = CourseLesson(
        id: 'l2',
        courseId: 'c1',
        moduleIndex: 0,
        title: 'Lesson 2',
        lessonType: 'video',
        durationMinutes: 10,
        videoUrl: 'https://',
      );
      expect((await repo.resolveVideoUrl(malformed)).isFailure, isTrue);

      const directHttp = CourseLesson(
        id: 'l3',
        courseId: 'c1',
        moduleIndex: 0,
        title: 'Lesson 3',
        lessonType: 'video',
        durationMinutes: 10,
        videoUrl: CourseLessonRepository.sampleAccessibleVideoUrl,
      );
      final directRes = await repo.resolveVideoUrl(directHttp);
      expect(directRes.isSuccess, isTrue);
      expect(
        directRes.dataOrNull,
        CourseLessonRepository.sampleAccessibleVideoUrl,
      );

      // Private Supabase Storage path must fail closed without backend auth.
      const storageVideo = CourseLesson(
        id: 'l4',
        courseId: 'c1',
        moduleIndex: 0,
        title: 'Protected Video',
        lessonType: 'video',
        durationMinutes: 10,
        videoUrl: 'eq-foundations/lesson1.mp4',
      );
      final storageRes = await repo.resolveVideoUrl(storageVideo);
      expect(storageRes.isFailure, isTrue);
    });
  });

  group('CourseVideoPlayer states', () {
    testWidgets('shows unavailable error state when videoUrl is empty',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: CourseVideoPlayer(videoUrl: null),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Video source is unavailable.'), findsOneWidget);
    });

    testWidgets('shows malformed URL error and invokes refresh callback on retry',
        (tester) async {
      var retried = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CourseVideoPlayer(
              videoUrl: 'not a url',
              onRefreshSource: () async {
                retried = true;
              },
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Invalid video URL.'), findsOneWidget);
      await tester.tap(find.text('Retry video'));
      await tester.pump();
      expect(retried, isTrue);
    });
  });

  group('AiAssistant validation and state', () {
    test('validateMessage enforces non-empty and max character bounds', () {
      expect(AiAssistantRepository.validateMessage('   '), isNotNull);
      expect(
        AiAssistantRepository.validateMessage(
          'a' * (AiAssistantRepository.maxMessageChars + 1),
        ),
        isNotNull,
      );
      expect(AiAssistantRepository.validateMessage('Explain EQ loops'), isNull);
    });

    test('trimHistory filters errors and caps history length', () {
      final now = DateTime.now();
      final messages = [
        for (var i = 0; i < 14; i++)
          AiChatMessage(
            role: i.isEven ? 'user' : 'assistant',
            content: 'Message $i',
            timestamp: now,
          ),
        AiChatMessage(
          role: 'assistant',
          content: 'Error detail',
          timestamp: now,
          isError: true,
        ),
      ];
      final trimmed = AiAssistantRepository.trimHistory(messages);
      expect(trimmed.length, AiAssistantRepository.maxHistoryMessages);
      expect(trimmed.any((m) => m['content'] == 'Error detail'), isFalse);
      expect(trimmed.last['content'], 'Message 13');
    });

    test('notifier refuses empty input and fails honestly without live backend',
        () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(aiAssistantProvider.notifier);
      expect(await notifier.send('  '), isFalse);
      expect(container.read(aiAssistantProvider).error, isNotNull);

      final ok = await notifier.send('What is EQ Foundations?');
      expect(ok, isFalse);
      final state = container.read(aiAssistantProvider);
      expect(state.sending, isFalse);
      expect(state.messages.length, 2);
      expect(state.messages.first.isUser, isTrue);
      expect(state.messages.last.isError, isTrue);

      notifier.clear();
      expect(container.read(aiAssistantProvider).messages, isEmpty);
    });

    testWidgets('AiAssistantFab opens responsive assistant UI with disclaimer',
        (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              floatingActionButton: AiAssistantFab(currentRoute: '/'),
              body: SizedBox(),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Ask AI'));
      await tester.pumpAndSettle();
      expect(find.text('Alchemy360 AI Assistant'), findsOneWidget);
      expect(
        find.textContaining('not a replacement for a human MT Alchemy trainer'),
        findsOneWidget,
      );
    });
  });

  group('Phase Four regression checks', () {
    test('ProgressRepository.completeLesson fails closed when unconfigured',
        () async {
      final res = await ProgressRepository().completeLesson(
        courseId: '11111111-1111-1111-1111-111111111101',
        lessonId: 'lesson-1',
        watchedRatio: 0.90,
      );
      expect(res.isFailure, isTrue);
    });

    test('OrderRepository.createPaymentCheckout fails closed when unconfigured',
        () async {
      final res = await OrderRepository().createPaymentCheckout('order-1');
      expect(res.isFailure, isTrue);
    });

    test('StorageRepository.validateObjectPath blocks traversal and empty keys',
        () {
      expect(StorageRepository.validateObjectPath(''), isNotNull);
      expect(StorageRepository.validateObjectPath('/etc/passwd'), isNotNull);
      expect(StorageRepository.validateObjectPath('../secret.mp4'), isNotNull);
      expect(
        StorageRepository.validateObjectPath(r'folder\file.mp4'),
        isNotNull,
      );
      expect(
        StorageRepository.validateObjectPath('eq-foundations/lesson1.mp4'),
        isNull,
      );
    });

    testWidgets('DigitalLibraryScreen renders cleanly inside single AppShell',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            cartRepositoryProvider.overrideWithValue(_TestCartRepository()),
          ],
          child: const MaterialApp(
            home: AppShell(
              route: '/digital-library',
              child: DigitalLibraryScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Your purchased toolkits & downloads'), findsOneWidget);
      expect(find.byType(AppShell), findsOneWidget);
    });
  });
}
