import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/backend.dart';
import '../../data/brand_data.dart';
import '../../data/models.dart';
import '../../repositories/learning_repository.dart';
import '../../state/cart_provider.dart';
import '../../state/learning_providers.dart';
import '../../state/providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/course_video_player.dart';

class CoursePlayerScreen extends ConsumerStatefulWidget {
  const CoursePlayerScreen({super.key});

  @override
  ConsumerState<CoursePlayerScreen> createState() => _CoursePlayerScreenState();
}

class _CoursePlayerScreenState extends ConsumerState<CoursePlayerScreen> {
  final _lessonRepo = CourseLessonRepository();
  String? _loadedCourseId;
  List<CourseLesson> _lessons = const [];
  bool _loadingLessons = true;
  String? _lessonsError;

  int _module = 0;
  int _contentTab = 0;
  bool _saving = false;

  String? _resolvedVideoUrl;
  String? _videoError;
  bool _videoWatchedEnough = false;
  double _maxWatchedRatio = 0.0;
  Duration _resumeDuration = Duration.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final activeId = ref.read(activeCourseIdProvider);
    if (_loadedCourseId != activeId) {
      _loadedCourseId = activeId;
      Future.microtask(() => _loadCourse(activeId));
    }
  }

  Future<void> _loadCourse(String courseId) async {
    setState(() {
      _loadingLessons = true;
      _lessonsError = null;
      _module = 0;
    });

    final lessonsRes = await _lessonRepo.lessonsForCourse(courseId);
    final resumeRatio =
        (await ref.read(progressRepositoryProvider).resumePosition(courseId))
            .dataOrNull ??
            0.0;

    if (!mounted) return;
    lessonsRes.when(
      success: (list) {
        final initialIdx = list.isEmpty
            ? 0
            : ((resumeRatio * list.length).floor()).clamp(0, list.length - 1);
        setState(() {
          _lessons = list;
          _module = initialIdx;
          _loadingLessons = false;
        });
        _resolveCurrentLessonVideo();
      },
      failure: (f) {
        setState(() {
          _loadingLessons = false;
          _lessonsError = f.message;
        });
      },
    );
  }

  Future<void> _resolveCurrentLessonVideo() async {
    if (_lessons.isEmpty || _module >= _lessons.length) return;
    final lesson = _lessons[_module];
    _videoWatchedEnough = !lesson.isVideo;
    _maxWatchedRatio = lesson.isVideo ? 0.0 : 1.0;
    if (!lesson.isVideo) {
      setState(() {
        _resolvedVideoUrl = null;
        _videoError = null;
      });
      return;
    }

    final res = await _lessonRepo.resolveVideoUrl(lesson);
    if (!mounted) return;
    res.when(
      success: (url) => setState(() {
        _resolvedVideoUrl = url;
        _videoError = null;
      }),
      failure: (f) => setState(() {
        _resolvedVideoUrl = null;
        _videoError = f.message;
      }),
    );
  }

  Future<void> _selectModule(String courseId, int index) async {
    setState(() {
      _module = index;
      _resumeDuration = Duration.zero;
    });
    if (Backend.isConfigured && _lessons.isNotEmpty) {
      await ref.read(progressRepositoryProvider).saveResumePosition(
            courseId,
            ((index + 1) / _lessons.length).clamp(0.0, 1.0),
          );
    }
    await _resolveCurrentLessonVideo();
  }

  Future<void> _markComplete(Course course, {bool fromPlayback = false}) async {
    if (_saving || _lessons.isEmpty) return;
    final lesson = _lessons[_module];
    if (lesson.isVideo && !_videoWatchedEnough && !fromPlayback) {
      // Allow explicit completion if video unavailable/offline, or warn if still watching.
      if (_videoError == null && _resolvedVideoUrl != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  'Watch at least 85% of the video lesson before marking it complete.')),
        );
        return;
      }
    }

    setState(() => _saving = true);
    final watchedRatio = !lesson.isVideo
        ? 1.0
        : (fromPlayback || _videoWatchedEnough)
            ? (_maxWatchedRatio >= 0.85 ? _maxWatchedRatio : 0.85)
            : _maxWatchedRatio;
    final res = await ref
        .read(enrolmentProvider.notifier)
        .completeLesson(course.id, lesson.id, watchedRatio: watchedRatio);
    if (!mounted) return;
    setState(() => _saving = false);

    res.when(
      success: (_) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Completed: ${lesson.title}')),
        );
        if (!fromPlayback && _module < _lessons.length - 1) {
          _selectModule(course.id, _module + 1);
        } else if (!fromPlayback && _module == _lessons.length - 1) {
          Navigator.pushNamed(context, '/quiz', arguments: course);
        }
      },
      failure: (f) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(f.message)));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeId = ref.watch(activeCourseIdProvider);
    final coursesAsync = ref.watch(coursesProvider);
    final courses =
        coursesAsync.valueOrNull?.dataOrNull ?? Content.courses;
    final course = courses.firstWhere(
      (c) => c.id == activeId,
      orElse: () => courses.first,
    );
    final enrolment = ref.watch(enrolmentProvider);
    final progress = enrolment.progressOf(course.id);
    final completedSet = enrolment.completedLessonsOf(course.id);
    final pct = (progress * 100).round();
    final narrow = isMobile(context);

    return Column(
      children: [
        _topBar(course: course, pct: pct, progress: progress),
        Padding(
          padding: const EdgeInsets.all(20),
          child: _loadingLessons
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 80),
                  child: Center(child: CircularProgressIndicator()),
                )
              : _lessonsError != null
                  ? EmptyState(
                      icon: Icons.error_outline_rounded,
                      title: 'Could not load lessons',
                      message: _lessonsError!,
                      action: PrimaryButton(
                        label: 'Retry',
                        onPressed: () => _loadCourse(course.id),
                      ),
                    )
                  : _lessons.isEmpty
                      ? EmptyState(
                          icon: Icons.video_library_outlined,
                          title: 'No lessons published yet',
                          message:
                              'Lessons for ${course.title} have not been published.',
                          action: GhostButton(
                            label: 'Back to Learning Hub',
                            onPressed: () =>
                                Navigator.pushNamed(context, '/upskilling'),
                          ),
                        )
                      : ResponsiveBuilder(
                          builder: (context, type) {
                            final sidebar = _moduleList(course, completedSet);
                            final content = _contentArea(course, narrow);

                            if (type == ScreenType.mobile) {
                              return Column(children: [
                                sidebar,
                                const SizedBox(height: 18),
                                content
                              ]);
                            }
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(width: 320, child: sidebar),
                                const SizedBox(width: 22),
                                Expanded(child: content),
                              ],
                            );
                          },
                        ),
        ),
      ],
    );
  }

  Widget _topBar(
      {required Course course, required int pct, required double progress}) {
    final currentTitle =
        _lessons.isNotEmpty && _module < _lessons.length
            ? _lessons[_module].title
            : 'Preparing lesson';
    return Container(
      width: double.infinity,
      color: AppColors.deepBlue,
      child: PageWidth(
        max: 1400,
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 24),
        child: ResponsiveBuilder(
          builder: (context, type) {
            final info = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  onTap: () => Navigator.pushNamed(context, '/upskilling'),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.arrow_back_rounded,
                          size: 17, color: AppColors.softYellow),
                      SizedBox(width: 6),
                      Text('Learning Hub',
                          style: TextStyle(
                              color: AppColors.softYellow,
                              fontSize: 13,
                              fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(course.title,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('Module ${_module + 1} · $currentTitle',
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: .75),
                        fontSize: 13.5)),
              ],
            );

            final progressWidget = ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Course Progress: $pct%',
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5)),
                      Text('${_module + 1} / ${_lessons.length} lessons',
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: .7),
                              fontSize: 12.5)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: progress),
                      duration: 800.ms,
                      curve: Curves.easeOutCubic,
                      builder: (context, v, _) => LinearProgressIndicator(
                        value: v,
                        minHeight: 9,
                        backgroundColor: Colors.white.withValues(alpha: .2),
                        valueColor: const AlwaysStoppedAnimation(
                            AppColors.softYellow),
                      ),
                    ),
                  ),
                ],
              ),
            );

            if (type == ScreenType.mobile) {
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [info, const SizedBox(height: 16), progressWidget]);
            }
            return Row(
              children: [
                Expanded(child: info),
                const SizedBox(width: 30),
                progressWidget,
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _moduleList(Course course, Set<String> completedSet) {
    return Panel(
      title: 'Course modules',
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          for (var i = 0; i < _lessons.length; i++)
            Builder(builder: (context) {
              final lesson = _lessons[i];
              final done = completedSet.contains(lesson.id);
              final current = i == _module;
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _selectModule(course.id, i),
                child: AnimatedContainer(
                  duration: 200.ms,
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: current ? AppColors.purpleSoft : AppColors.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: current
                          ? AppColors.purple.withValues(alpha: .45)
                          : AppColors.border,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: done
                              ? AppColors.success
                              : current
                                  ? AppColors.purple
                                  : AppColors.border,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          done
                              ? Icons.check_rounded
                              : lesson.isQuiz
                                  ? Icons.quiz_rounded
                                  : lesson.lessonType == 'pdf'
                                      ? Icons.description_rounded
                                      : Icons.play_arrow_rounded,
                          size: 16,
                          color:
                              done || current ? Colors.white : AppColors.muted,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(lesson.title,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                    color: AppColors.ink)),
                            const SizedBox(height: 3),
                            Text(
                              '${lesson.lessonType.toUpperCase()} · ${lesson.durationMinutes} min',
                              style: const TextStyle(
                                  fontSize: 11.5, color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                      if (current)
                        const Icon(Icons.chevron_right_rounded,
                            color: AppColors.purple),
                    ],
                  ),
                ),
              );
            }),
          const SizedBox(height: 6),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => Navigator.pushNamed(context, '/digital-library'),
            child: const Row(
              children: [
                Icon(Icons.download_rounded, size: 17, color: AppColors.muted),
                SizedBox(width: 8),
                Text('Course resources & library',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.deepBlue)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _contentArea(Course course, bool narrow) {
    final lesson = _lessons[_module];

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (lesson.isVideo)
            CourseVideoPlayer(
              videoUrl: _resolvedVideoUrl,
              fallbackImageUrl: course.image,
              errorMessage: _videoError,
              initialPosition: _resumeDuration,
              onRefreshSource: _resolveCurrentLessonVideo,
              onProgressRatio: (ratio) {
                if (ratio > _maxWatchedRatio) _maxWatchedRatio = ratio;
                if (ratio >= 0.85) _videoWatchedEnough = true;
                if (Backend.isConfigured) {
                  ref.read(progressRepositoryProvider).saveResumePosition(
                        course.id,
                        ((_module + ratio) / _lessons.length).clamp(0.0, 1.0),
                      );
                  ref.read(progressRepositoryProvider).reportLessonWatch(
                        courseId: course.id,
                        lessonId: lesson.id,
                        watchedRatio: ratio,
                      );
                }
              },
              onCompleted: () {
                _videoWatchedEnough = true;
                _markComplete(course, fromPlayback: true);
              },
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: const LinearGradient(
                  colors: [Color(0xFF16375C), Color(0xFF3E2E6B)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    lesson.isQuiz
                        ? Icons.quiz_rounded
                        : Icons.description_rounded,
                    size: 40,
                    color: AppColors.softYellow,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    lesson.isQuiz
                        ? 'Final Course Assessment'
                        : 'Reading & Workbook Activity',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    lesson.isQuiz
                        ? 'Score at least 4 out of 5 to complete the course and unlock your certificate.'
                        : 'Review the guide below and mark complete when finished.',
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: .82),
                        fontSize: 14),
                  ),
                  if (lesson.isQuiz) ...[
                    const SizedBox(height: 16),
                    PrimaryButton(
                      label: 'Start assessment',
                      icon: Icons.play_arrow_rounded,
                      onPressed: () => Navigator.pushNamed(context, '/quiz',
                          arguments: course),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 20),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0;
                    i <
                        const ['Overview', 'Transcript', 'Notes', 'Practice']
                            .length;
                    i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(const [
                        'Overview',
                        'Transcript',
                        'Notes',
                        'Practice'
                      ][i]),
                      selected: _contentTab == i,
                      selectedColor: AppColors.deepBlue,
                      labelStyle: TextStyle(
                        color: _contentTab == i ? Colors.white : AppColors.ink,
                        fontWeight: FontWeight.w700,
                      ),
                      onSelected: (_) => setState(() => _contentTab = i),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(lesson.title,
              style:
                  const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          Text(
            _contentTab == 0
                ? (lesson.contentMarkdown.isNotEmpty
                    ? lesson.contentMarkdown
                    : 'In this module you practise recognising emotional signals and applying structured leadership frameworks.')
                : _contentTab == 1
                    ? 'Accessible lesson transcript for review, study notes, and screen readers.'
                    : _contentTab == 2
                        ? 'Downloadable workbook materials and templates live in your Digital Library once unlocked.'
                        : 'Apply this module with a real team conversation this week before attempting the final assessment.',
            style: const TextStyle(height: 1.7, fontSize: 15),
          ),
          const SizedBox(height: 24),
          ResponsiveBuilder(
            builder: (context, type) {
              final prev = GhostButton(
                label: 'Previous',
                icon: Icons.arrow_back_rounded,
                onPressed: _module == 0
                    ? null
                    : () => _selectModule(course.id, _module - 1),
              );
              final done = PrimaryButton(
                label: _saving ? 'Saving…' : 'Mark Complete',
                icon: Icons.check_rounded,
                onPressed: _saving ? () {} : () => _markComplete(course),
              );
              final next = GhostButton(
                label: 'Next',
                icon: Icons.arrow_forward_rounded,
                onPressed: _module == _lessons.length - 1
                    ? null
                    : () => _selectModule(course.id, _module + 1),
              );

              if (type == ScreenType.mobile) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    prev,
                    const SizedBox(height: 10),
                    done,
                    const SizedBox(height: 10),
                    next,
                  ],
                );
              }
              return Row(
                children: [
                  prev,
                  const SizedBox(width: 12),
                  done,
                  const SizedBox(width: 12),
                  next,
                  const Spacer(),
                  GhostButton(
                    label: 'Take quiz',
                    compact: true,
                    onPressed: () =>
                        Navigator.pushNamed(context, '/quiz', arguments: course),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
