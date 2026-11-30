import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/backend.dart';
import '../../data/models.dart';
import '../../state/learning_providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// Assessment UI backed by [quizProvider].
/// Server-graded when configured; clearly labelled demo grading otherwise.
class QuizScreen extends ConsumerStatefulWidget {
  const QuizScreen({super.key});

  @override
  ConsumerState<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<QuizScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      final arg = ModalRoute.of(context)?.settings.arguments;
      final courseId = arg is Course
          ? arg.id
          : ref.read(activeCourseIdProvider);
      ref.read(activeCourseIdProvider.notifier).select(courseId);
      ref.read(quizProvider.notifier).load(courseId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(quizProvider);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: session.loading
              ? const Center(child: CircularProgressIndicator())
              : session.error != null
                  ? EmptyState(
                      icon: Icons.error_outline_rounded,
                      title: 'Assessment unavailable',
                      message: session.error!,
                      action: PrimaryButton(
                        label: 'Back to course',
                        onPressed: () =>
                            Navigator.pushNamed(context, '/course'),
                      ),
                    )
                  : session.submitted
                      ? _result(session)
                      : session.questions.isEmpty
                          ? const EmptyState(
                              icon: Icons.quiz_outlined,
                              title: 'No questions',
                              message:
                                  'This course has no published assessment yet.',
                            )
                          : _question(session),
        ),
      ),
    );
  }

  Widget _question(QuizSession session) {
    final q = session.current;
    if (q == null) return const SizedBox.shrink();
    final pct = (session.index + 1) / session.questions.length;
    final selected = session.answers[session.index];

    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.deepBlue.withValues(alpha: .07),
            blurRadius: 34,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Tag(label: 'QUIZ / ASSESSMENT', color: AppColors.purple),
              const SizedBox(width: 12),
              Text(
                  'Question ${session.index + 1} of ${session.questions.length}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, color: AppColors.muted)),
              const Spacer(),
              if (session.demoGrading)
                const Tag(label: 'DEMO GRADING', color: AppColors.warning),
            ],
          ),
          if (session.demoGrading) ...[
            const SizedBox(height: 10),
            const Text(
              'Backend not configured — answers are graded on this device and do not issue a verifiable certificate.',
              style: TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
          ],
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: pct),
              duration: 600.ms,
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 9,
                backgroundColor: AppColors.border,
                valueColor: const AlwaysStoppedAnimation(AppColors.purple),
              ),
            ),
          ),
          const SizedBox(height: 26),
          Text(q.question,
              style: const TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w800, height: 1.4)),
          const SizedBox(height: 24),
          for (var i = 0; i < q.options.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => ref.read(quizProvider.notifier).select(i),
                child: AnimatedContainer(
                  duration: 200.ms,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: selected == i
                        ? AppColors.purpleSoft
                        : AppColors.bg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected == i
                          ? AppColors.purple
                          : AppColors.border,
                      width: selected == i ? 1.6 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: selected == i
                              ? AppColors.purple
                              : Colors.white,
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          String.fromCharCode(65 + i),
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            color: selected == i
                                ? Colors.white
                                : AppColors.muted,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(q.options[i],
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: selected == i
                                    ? FontWeight.w700
                                    : FontWeight.w500)),
                      ),
                      if (selected == i)
                        const Icon(Icons.check_circle_rounded,
                            color: AppColors.purple, size: 22),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 12),
          ResponsiveBuilder(
            builder: (context, type) {
              final isLast = session.index == session.questions.length - 1;
              final nav = Row(
                children: [
                  if (session.index > 0)
                    GhostButton(
                      label: 'Previous',
                      compact: true,
                      onPressed: () =>
                          ref.read(quizProvider.notifier).previous(),
                    ),
                  const SizedBox(width: 12),
                  PrimaryButton(
                    label: isLast
                        ? 'Submit assessment'
                        : 'Next question',
                    icon: Icons.arrow_forward_rounded,
                    compact: true,
                    onPressed: selected == null
                        ? null
                        : () => ref.read(quizProvider.notifier).next(),
                  ),
                ],
              );
              if (type == ScreenType.mobile) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PrimaryButton(
                      label:
                          isLast ? 'Submit assessment' : 'Next question',
                      onPressed: selected == null
                          ? null
                          : () => ref.read(quizProvider.notifier).next(),
                      wide: true,
                    ),
                  ],
                );
              }
              return nav;
            },
          ),
        ],
      ),
    ).animate().fadeIn(duration: 380.ms);
  }

  Widget _result(QuizSession session) {
    final attempt = session.attempt;
    final passed = session.passed;
    final score = attempt?.score ?? session.score;
    final total = attempt?.total ?? session.questions.length;

    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.deepBlue.withValues(alpha: .07),
            blurRadius: 34,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 76,
                height: 76,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: passed
                      ? AppColors.success.withValues(alpha: .15)
                      : AppColors.danger.withValues(alpha: .15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  passed ? Icons.emoji_events_rounded : Icons.refresh_rounded,
                  size: 38,
                  color: passed ? AppColors.success : AppColors.danger,
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      passed ? 'Assessment passed' : 'Not passed yet',
                      style: const TextStyle(
                          fontSize: 24, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Score $score / $total · pass mark $quizPassNumerator/$quizPassDenominator',
                      style: const TextStyle(
                          fontSize: 15, color: AppColors.muted),
                    ),
                    if (session.demoGrading) ...[
                      const SizedBox(height: 6),
                      const Text(
                        'Demo grading — not a verified result. Configure the backend for server-graded attempts and certificates.',
                        style:
                            TextStyle(fontSize: 12.5, color: AppColors.warning),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Wrap(
            spacing: 12,
            children: [
              PrimaryButton(
                label: passed ? 'View certificate' : 'Retake assessment',
                icon: passed
                    ? Icons.workspace_premium_rounded
                    : Icons.refresh_rounded,
                onPressed: passed
                    ? () => Navigator.pushNamed(context, '/certificate')
                    : () => ref.read(quizProvider.notifier).retake(),
              ),
              GhostButton(
                label: 'Back to course',
                onPressed: () => Navigator.pushNamed(context, '/player'),
              ),
            ],
          ),
          if (!Backend.isConfigured && !passed) ...[
            const SizedBox(height: 14),
            const Text(
              'Certificates require the backend so completion rules are enforced server-side.',
              style: TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
          ],
        ],
      ),
    ).animate().fadeIn(duration: 400.ms);
  }
}
