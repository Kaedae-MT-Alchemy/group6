import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../repositories/ai_assistant_repository.dart';
import 'providers.dart';

final aiAssistantRepositoryProvider = Provider<AiAssistantRepository>((ref) {
  return AiAssistantRepository();
});

class AiAssistantState {
  final List<AiChatMessage> messages;
  final bool sending;
  final String? error;
  final String? disclaimer;

  const AiAssistantState({
    this.messages = const [],
    this.sending = false,
    this.error,
    this.disclaimer,
  });

  AiAssistantState copyWith({
    List<AiChatMessage>? messages,
    bool? sending,
    String? error,
    bool clearError = false,
    String? disclaimer,
  }) {
    return AiAssistantState(
      messages: messages ?? this.messages,
      sending: sending ?? this.sending,
      error: clearError ? null : (error ?? this.error),
      disclaimer: disclaimer ?? this.disclaimer,
    );
  }
}

class AiAssistantNotifier extends Notifier<AiAssistantState> {
  @override
  AiAssistantState build() {
    ref.watch(currentUserProvider);
    return const AiAssistantState();
  }

  void clear() {
    state = const AiAssistantState();
  }

  void dismissError() {
    state = state.copyWith(clearError: true);
  }

  Future<bool> send(String rawText, {String route = '/'}) async {
    if (state.sending) return false;
    final validationError = AiAssistantRepository.validateMessage(rawText);
    if (validationError != null) {
      state = state.copyWith(error: validationError);
      return false;
    }

    final text = rawText.trim();
    final priorHistory = List<AiChatMessage>.from(state.messages);
    final userMsg = AiChatMessage(
      role: 'user',
      content: text,
      timestamp: DateTime.now(),
    );

    state = state.copyWith(
      messages: [...priorHistory, userMsg],
      sending: true,
      clearError: true,
    );

    final res = await ref.read(aiAssistantRepositoryProvider).ask(
          message: text,
          history: priorHistory,
          route: route,
        );

    return res.when(
      success: (reply) {
        final assistantMsg = AiChatMessage(
          role: 'assistant',
          content: reply.reply,
          timestamp: DateTime.now(),
        );
        state = state.copyWith(
          messages: [...state.messages, assistantMsg],
          sending: false,
          clearError: true,
          disclaimer: reply.disclaimer ?? state.disclaimer,
        );
        return true;
      },
      failure: (f) {
        final errMsg = AiChatMessage(
          role: 'assistant',
          content: f.message,
          timestamp: DateTime.now(),
          isError: true,
        );
        state = state.copyWith(
          messages: [...state.messages, errMsg],
          sending: false,
          error: f.message,
        );
        return false;
      },
    );
  }
}

final aiAssistantProvider =
    NotifierProvider<AiAssistantNotifier, AiAssistantState>(
  AiAssistantNotifier.new,
);
