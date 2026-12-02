import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/backend.dart';
import '../repositories/ai_assistant_repository.dart';
import '../state/assistant_provider.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';

/// Floating entry button opening the Alchemy360 AI learning & navigation
/// assistant panel.
class AiAssistantFab extends StatelessWidget {
  final String currentRoute;
  const AiAssistantFab({super.key, required this.currentRoute});

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton.extended(
      heroTag: null,
      onPressed: () => showAiAssistantSheet(context, route: currentRoute),
      backgroundColor: AppColors.deepBlue,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.auto_awesome_rounded, color: AppColors.softYellow),
      label: const Text(
        'Ask AI',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Opens a responsive modal assistant dialog (desktop/tablet) or bottom sheet
/// (mobile) preserving session context while active.
Future<void> showAiAssistantSheet(
  BuildContext context, {
  required String route,
}) {
  final wide = MediaQuery.sizeOf(context).width >= 720;
  if (wide) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480, maxHeight: 640),
          child: _AiAssistantPanel(currentRoute: route, isDialog: true),
        ),
      ),
    );
  }

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: FractionallySizedBox(
        heightFactor: 0.86,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: _AiAssistantPanel(currentRoute: route, isDialog: false),
        ),
      ),
    ),
  );
}

class _AiAssistantPanel extends ConsumerStatefulWidget {
  final String currentRoute;
  final bool isDialog;

  const _AiAssistantPanel({
    required this.currentRoute,
    required this.isDialog,
  });

  @override
  ConsumerState<_AiAssistantPanel> createState() => _AiAssistantPanelState();
}

class _AiAssistantPanelState extends ConsumerState<_AiAssistantPanel> {
  final _ctrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  static const _starterPrompts = [
    'Which course fits Emotional Intelligence beginners?',
    'How does psychological safety improve team meetings?',
    'How do quizzes and certificates work?',
    'How do I contact an MT Alchemy trainer?',
  ];

  @override
  void dispose() {
    _ctrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _submit([String? preset]) async {
    final text = preset ?? _ctrl.text;
    if (preset == null) {
      final err = AiAssistantRepository.validateMessage(text);
      if (err == null) _ctrl.clear();
    }
    final ok = await ref
        .read(aiAssistantProvider.notifier)
        .send(text, route: widget.currentRoute);
    if (mounted) _scrollToBottom();
    if (!ok && preset == null && text.trim().isEmpty) {
      // Keep user text untouched if validation failed on empty input.
    }
  }

  String _formatTime(DateTime t) {
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(aiAssistantProvider);
    final configured = ref.watch(backendConfiguredProvider);
    final user = ref.watch(currentUserProvider).valueOrNull;
    final canChat = configured && user != null;

    return Material(
      color: AppColors.bg,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 14, 10, 14),
            color: AppColors.deepBlue,
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.softYellow.withValues(alpha: .16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    color: AppColors.softYellow,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Alchemy360 AI Assistant',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5,
                        ),
                      ),
                      Text(
                        'EQ, Leadership & Learning Guide',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                if (state.messages.isNotEmpty)
                  IconButton(
                    tooltip: 'Clear chat',
                    onPressed: () =>
                        ref.read(aiAssistantProvider.notifier).clear(),
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: Colors.white70,
                      size: 20,
                    ),
                  ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline_rounded,
                    size: 16, color: AppColors.purple),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    state.disclaimer ??
                        'AI assistant — responses are automated study and navigation help, not a replacement for a human MT Alchemy trainer or therapist.',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.muted,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (!canChat)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.softYellow.withValues(alpha: .16),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.softYellow),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    !configured
                        ? Backend.diagnosticMessage
                        : 'Sign in with your Alchemy360 account to ask the AI assistant questions about your courses and MT Alchemy programmes.',
                    style: const TextStyle(fontSize: 12.5, height: 1.5),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (configured && user == null)
                        FilledButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            Navigator.pushNamed(context, '/login');
                          },
                          icon: const Icon(Icons.login_rounded, size: 16),
                          label: const Text('Sign in'),
                        ),
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          Navigator.pushNamed(context, '/contact');
                        },
                        icon: const Icon(Icons.mail_outline_rounded, size: 16),
                        label: const Text('Contact MT Alchemy'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          Expanded(
            child: state.messages.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const Text(
                        'Try asking about MT Alchemy programmes, EQ habits, or navigating Alchemy360:',
                        style: TextStyle(
                          fontSize: 13.5,
                          color: AppColors.muted,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final prompt in _starterPrompts)
                            ActionChip(
                              label: Text(
                                prompt,
                                style: const TextStyle(fontSize: 12.5),
                              ),
                              backgroundColor: AppColors.surface,
                              side: const BorderSide(color: AppColors.border),
                              onPressed:
                                  state.sending ? null : () => _submit(prompt),
                            ),
                        ],
                      ),
                    ],
                  )
                : ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                    itemCount: state.messages.length + (state.sending ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index >= state.messages.length) {
                        return Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                                SizedBox(width: 10),
                                Text(
                                  'Thinking…',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      final msg = state.messages[index];
                      final isUser = msg.isUser;
                      final bgColor = msg.isError
                          ? AppColors.danger.withValues(alpha: .08)
                          : (isUser ? AppColors.deepBlue : AppColors.surface);
                      final fgColor = msg.isError
                          ? AppColors.danger
                          : (isUser ? Colors.white : AppColors.ink);
                      final borderColor = msg.isError
                          ? AppColors.danger.withValues(alpha: .35)
                          : (isUser ? AppColors.deepBlue : AppColors.border);

                      return Align(
                        alignment: isUser
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 360),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                            decoration: BoxDecoration(
                              color: bgColor,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: borderColor),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SelectableText(
                                  msg.content,
                                  style: TextStyle(
                                    color: fgColor,
                                    fontSize: 13.5,
                                    height: 1.5,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _formatTime(msg.timestamp),
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: isUser
                                        ? Colors.white60
                                        : AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          if (state.error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded,
                      size: 15, color: AppColors.danger),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      state.error!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.danger,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    maxLength: AiAssistantRepository.maxMessageChars,
                    maxLines: 3,
                    minLines: 1,
                    enabled: !state.sending,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _submit(),
                    decoration: const InputDecoration(
                      hintText: 'Ask about EQ, leadership, courses…',
                      counterText: '',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: state.sending ? null : () => _submit(),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.deepBlue,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                  ),
                  child: const Icon(Icons.send_rounded, size: 18),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
