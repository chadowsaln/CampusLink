import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:campuslink_ai_tutor/campuslink_ai_tutor.dart';
import 'package:campuslink_core/campuslink_core.dart';
// ignore: implementation_imports
import 'package:campuslink_ai_tutor/src/data/datasources/fast_api_ai_remote_datasource.dart';
// ignore: implementation_imports
import 'package:campuslink_ai_tutor/src/data/datasources/local_ai_cache_datasource.dart';
// ignore: implementation_imports
import 'package:campuslink_ai_tutor/src/data/datasources/supabase_doc_storage_datasource.dart';
// ignore: implementation_imports
import 'package:campuslink_ai_tutor/src/data/repositories/ai_tutor_repository_impl.dart';

class MockFastApiDs extends Mock implements FastApiAiRemoteDataSource {}
class MockStorageDs extends Mock implements SupabaseDocStorageDatasource {}
class MockLocalDs extends Mock implements LocalAiCacheDatasource {}

AiTutorRepositoryImpl _makeRepo(ConnectivityStatus status) =>
    AiTutorRepositoryImpl(
      remote: MockFastApiDs(),
      storage: MockStorageDs(),
      local: MockLocalDs(),
      connectivityStatus: status,
    );

void main() {
  setUpAll(() {
    registerFallbackValue(File(''));
    registerFallbackValue(FlashcardMastery.mastered);
    registerFallbackValue(QuizDifficulty.medium);
    registerFallbackValue(<QuestionType>[]);
  });

  group('AiTutorRepositoryImpl — offline guard', () {
    late AiTutorRepositoryImpl repo;

    setUp(() {
      repo = _makeRepo(ConnectivityStatus.offline);
    });

    test('uploadDocument throws AppFailure.network when offline', () async {
      expect(
        () => repo.uploadDocument(
          file: File('test.pdf'),
          userId: 'user-1',
        ),
        throwsA(isA<AppFailure>()),
      );
    });

    test('ingestDocument throws when offline', () async {
      expect(
        () => repo.ingestDocument('doc-1'),
        throwsA(isA<AppFailure>()),
      );
    });

    test('getQuotaStatus throws when offline', () async {
      expect(
        () => repo.getQuotaStatus(),
        throwsA(isA<AppFailure>()),
      );
    });

    test('summarize throws when offline', () async {
      expect(
        () => repo.summarize(documentId: 'doc-1'),
        throwsA(isA<AppFailure>()),
      );
    });

    test('generateQuiz throws when offline', () async {
      expect(
        () => repo.generateQuiz(documentId: 'doc-1'),
        throwsA(isA<AppFailure>()),
      );
    });

    test('generateFlashcards throws when offline', () async {
      expect(
        () => repo.generateFlashcards(documentId: 'doc-1'),
        throwsA(isA<AppFailure>()),
      );
    });

    test('sendChatMessage throws when offline', () async {
      expect(
        () => repo.sendChatMessage(
          message: 'سؤال',
          documentIds: ['doc-1'],
        ),
        throwsA(isA<AppFailure>()),
      );
    });
  });

  group('AiTutorRepositoryImpl — cached reads work offline', () {
    late AiTutorRepositoryImpl repo;
    late MockLocalDs localDs;

    setUp(() {
      localDs = MockLocalDs();
      repo = AiTutorRepositoryImpl(
        remote: MockFastApiDs(),
        storage: MockStorageDs(),
        local: localDs,
        connectivityStatus: ConnectivityStatus.offline,
      );
    });

    test('getCachedQuizzes reads from local DS', () async {
      when(() => localDs.getCachedQuizzes(documentId: any(named: 'documentId')))
          .thenAnswer((_) async => []);

      final result = await repo.getCachedQuizzes();
      expect(result, isEmpty);
      verify(() => localDs.getCachedQuizzes(documentId: null)).called(1);
    });

    test('getCachedFlashcardDecks reads from local DS', () async {
      when(() => localDs.getCachedFlashcardDecks(
              documentId: any(named: 'documentId')))
          .thenAnswer((_) async => []);

      final result = await repo.getCachedFlashcardDecks();
      expect(result, isEmpty);
      verify(() => localDs.getCachedFlashcardDecks(documentId: null)).called(1);
    });

    test('listCachedSessions reads from local DS', () async {
      when(() => localDs.listSessions(sessionType: any(named: 'sessionType')))
          .thenAnswer((_) async => []);

      final result = await repo.listCachedSessions();
      expect(result, isEmpty);
      verify(() => localDs.listSessions(sessionType: null)).called(1);
    });

    test('updateFlashcardMastery works offline via local DS', () async {
      when(() => localDs.updateFlashcardMastery(any(), any()))
          .thenAnswer((_) async {});

      await repo.updateFlashcardMastery(
        flashcardId: 'c1',
        mastery: FlashcardMastery.mastered,
      );

      verify(() => localDs.updateFlashcardMastery('c1', FlashcardMastery.mastered))
          .called(1);
    });
  });

  group('AiTutorRepositoryImpl — quota exhausted (429)', () {
    test('QuotaExceededFailure propagates from remote', () async {
      final mockRemote = MockFastApiDs();
      final repo = AiTutorRepositoryImpl(
        remote: mockRemote,
        storage: MockStorageDs(),
        local: MockLocalDs(),
        connectivityStatus: ConnectivityStatus.online,
      );

      when(() => mockRemote.getQuotaStatus())
          .thenThrow(const QuotaExceededFailure('Daily limit reached'));

      expect(
        () => repo.getQuotaStatus(),
        throwsA(isA<AppFailure>()),
      );
    });
  });
}
