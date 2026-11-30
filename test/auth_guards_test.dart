import 'package:flutter_test/flutter_test.dart';
import 'package:mt_alchemy/repositories/auth_repository.dart';
import 'package:mt_alchemy/repositories/learning_repository.dart';
import 'package:mt_alchemy/repositories/storage_repository.dart';
import 'package:mt_alchemy/routes.dart';

void main() {
  group('RBAC route guards', () {
    test('unauthenticated users are redirected from protected routes to login', () {
      for (final route in [
        '/dashboard',
        '/player',
        '/quiz',
        '/certificate',
        '/orders',
        '/digital-library',
        '/employer',
        '/employer/employees',
        '/employer/assign',
        '/employer/reports',
        '/trainer',
        '/admin',
      ]) {
        final redir = redirectForAccess(
          required: accessFor(route),
          signedIn: false,
          role: null,
          currentRoute: route,
        );
        expect(redir, startsWith('/login?next='), reason: route);
      }
    });

    test('learners cannot access employer, trainer, or admin portals', () {
      for (final route in ['/employer', '/trainer', '/admin']) {
        final redir = redirectForAccess(
          required: accessFor(route),
          signedIn: true,
          role: 'learner',
          currentRoute: route,
        );
        expect(redir, '/dashboard', reason: route);
      }
    });

    test('employers cannot access trainer or admin portals', () {
      expect(
        redirectForAccess(
          required: accessFor('/employer'),
          signedIn: true,
          role: 'employer',
          currentRoute: '/employer',
        ),
        isNull,
      );
      expect(
        redirectForAccess(
          required: accessFor('/trainer'),
          signedIn: true,
          role: 'employer',
          currentRoute: '/trainer',
        ),
        '/employer',
      );
      expect(
        redirectForAccess(
          required: accessFor('/admin'),
          signedIn: true,
          role: 'employer',
          currentRoute: '/admin',
        ),
        '/employer',
      );
    });

    test('trainers can access trainer and learner areas but not admin', () {
      expect(
        redirectForAccess(
          required: accessFor('/trainer'),
          signedIn: true,
          role: 'trainer',
          currentRoute: '/trainer',
        ),
        isNull,
      );
      expect(
        redirectForAccess(
          required: accessFor('/admin'),
          signedIn: true,
          role: 'trainer',
          currentRoute: '/admin',
        ),
        '/trainer',
      );
    });

    test('administrators can access every protected area', () {
      for (final route in ['/dashboard', '/employer', '/trainer', '/admin']) {
        expect(
          redirectForAccess(
            required: accessFor(route),
            signedIn: true,
            role: 'administrator',
            currentRoute: route,
          ),
          isNull,
          reason: route,
        );
      }
    });

    test('UserProfile.homeRoute routes each role to its portal', () {
      UserProfile make(String role) => UserProfile(
            id: 'u1',
            email: 'u@example.com',
            displayName: 'User',
            role: role,
          );
      expect(make('learner').homeRoute, '/dashboard');
      expect(make('employer').homeRoute, '/employer');
      expect(make('trainer').homeRoute, '/trainer');
      expect(make('administrator').homeRoute, '/admin');
    });
  });

  group('Storage upload validation', () {
    test('rejects empty files, oversized files, and disallowed extensions', () {
      expect(
        StorageRepository.validateUpload(
          fileName: 'avatar.png',
          byteLength: 0,
          allowedExtensions: StorageRepository.imageExtensions,
          maxBytes: StorageRepository.maxAvatarBytes,
        ),
        isNotNull,
      );
      expect(
        StorageRepository.validateUpload(
          fileName: 'avatar.png',
          byteLength: StorageRepository.maxAvatarBytes + 1,
          allowedExtensions: StorageRepository.imageExtensions,
          maxBytes: StorageRepository.maxAvatarBytes,
        ),
        isNotNull,
      );
      expect(
        StorageRepository.validateUpload(
          fileName: 'script.exe',
          byteLength: 1024,
          allowedExtensions: StorageRepository.imageExtensions,
          maxBytes: StorageRepository.maxAvatarBytes,
        ),
        isNotNull,
      );
      expect(
        StorageRepository.validateUpload(
          fileName: 'photo.webp',
          byteLength: 2048,
          allowedExtensions: StorageRepository.imageExtensions,
          maxBytes: StorageRepository.maxAvatarBytes,
        ),
        isNull,
      );
    });
  });

  group('Quiz grading rules', () {
    test('pass threshold is 4/5 and local practice grades accurately', () {
      expect(QuizRepository.isPassing(3, 5), isFalse);
      expect(QuizRepository.isPassing(4, 5), isTrue);
      final qs = QuizRepository.demoQuestionsWithAnswers;
      final passAttempt = QuizRepository().gradeLocally(
        courseId: 'eq-101',
        answers: [for (final q in qs) q.correctIndex!],
        questionsWithAnswers: qs,
      );
      expect(passAttempt.passed, isTrue);
      expect(passAttempt.score, 5);
    });
  });
}
