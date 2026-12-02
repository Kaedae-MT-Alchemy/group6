import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/backend.dart';
import '../core/result.dart';

/// Chat message within the active Alchemy360 AI assistant session.
class AiChatMessage {
  final String role; // 'user' or 'assistant'
  final String content;
  final DateTime timestamp;
  final bool isError;

  const AiChatMessage({
    required this.role,
    required this.content,
    required this.timestamp,
    this.isError = false,
  });

  bool get isUser => role == 'user';

  Map<String, String> toApiJson() => {
        'role': role,
        'content': content,
      };
}

/// Structured server reply from the `ai-assistant` Edge Function.
class AiAssistantReply {
  final String reply;
  final String? provider;
  final String? model;
  final String? disclaimer;

  const AiAssistantReply({
    required this.reply,
    this.provider,
    this.model,
    this.disclaimer,
  });
}

/// Repository communicating exclusively with the server-side `ai-assistant`
/// Supabase Edge Function. No AI provider keys ever live in the Flutter app.
class AiAssistantRepository {
  static const int maxMessageChars = 1500;
  static const int maxHistoryMessages = 10;
  static const Duration requestTimeout = Duration(seconds: 22);

  /// Validates user input before sending to the backend.
  static String? validateMessage(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return 'Please enter a question for the assistant.';
    }
    if (trimmed.length > maxMessageChars) {
      return 'Please keep questions under $maxMessageChars characters.';
    }
    return null;
  }

  /// Trims session history cleanly to stay within server bounds.
  static List<Map<String, String>> trimHistory(List<AiChatMessage> history) {
    final valid = history.where((m) => !m.isError && m.content.trim().isNotEmpty);
    final tail = valid.length <= maxHistoryMessages
        ? valid
        : valid.skip(valid.length - maxHistoryMessages);
    return [
      for (final m in tail) m.toApiJson(),
    ];
  }

  Future<Result<AiAssistantReply>> ask({
    required String message,
    List<AiChatMessage> history = const [],
    String route = '/',
  }) async {
    final validationError = validateMessage(message);
    if (validationError != null) {
      return Failure(AppFailure(validationError, code: 'invalid_input'));
    }

    if (!Backend.isConfigured) {
      return const Failure(
        AppFailure.unconfigured(
          'Connect the live Supabase backend and sign in to chat with the Alchemy360 AI assistant.',
        ),
      );
    }

    if (Backend.client.auth.currentUser == null) {
      return const Failure(
        AppFailure.unauthorized(
          'Please sign in to chat with the Alchemy360 AI assistant.',
        ),
      );
    }

    try {
      final response = await Backend.client.functions
          .invoke(
            'ai-assistant',
            body: {
              'message': message.trim(),
              'history': trimHistory(history),
              'route': route.trim(),
            },
          )
          .timeout(requestTimeout);

      final data = response.data;
      if (data is Map) {
        final reply = data['reply']?.toString().trim() ?? '';
        if (reply.isNotEmpty) {
          return Success(
            AiAssistantReply(
              reply: reply,
              provider: data['provider']?.toString(),
              model: data['model']?.toString(),
              disclaimer: data['disclaimer']?.toString(),
            ),
          );
        }
        final errMsg = data['message']?.toString().trim();
        if (errMsg != null && errMsg.isNotEmpty) {
          return Failure(AppFailure(errMsg, code: data['error']?.toString()));
        }
      }

      return const Failure(
        AppFailure('The AI assistant returned an unexpected response.'),
      );
    } on TimeoutException {
      return const Failure(
        AppFailure(
          'The AI assistant took too long to respond. Please try again.',
          code: 'timeout',
        ),
      );
    } on FunctionException catch (e) {
      final details = e.details;
      final serverMessage =
          details is Map ? details['message']?.toString().trim() : null;
      final serverCode =
          details is Map ? details['error']?.toString().trim() : null;
      if (e.status == 401) {
        return Failure(
          AppFailure.unauthorized(
            serverMessage ?? 'Session expired. Please sign in again.',
          ),
        );
      }
      if (e.status == 503) {
        return Failure(
          AppFailure(
            serverMessage ??
                'The AI assistant service is not configured on the server yet.',
            code: serverCode ?? 'ai_unconfigured',
          ),
        );
      }
      if (e.status == 429) {
        return Failure(
          AppFailure(
            serverMessage ??
                'Rate limit reached. Please wait a moment and try again.',
            code: 'rate_limited',
          ),
        );
      }
      return Failure(
        AppFailure(
          serverMessage ?? 'The AI assistant could not answer right now.',
          code: serverCode ?? 'assistant_error',
        ),
      );
    } on Exception catch (e) {
      return Failure(
        AppFailure.fromObject(
          e,
          fallback: 'Could not reach the AI assistant right now.',
        ),
      );
    }
  }
}
