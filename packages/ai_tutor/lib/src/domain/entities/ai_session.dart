import 'package:flutter/foundation.dart';

/// Type of an AI session.
enum SessionType { summary, explain, quiz, flashcards, chat }

/// A source citation from the document, referencing a specific page.
@immutable
class Citation {
  const Citation({
    required this.chunkId,
    required this.pageNumber,
    required this.excerpt,
  });

  final String chunkId;
  final int pageNumber;
  final String excerpt;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Citation &&
          runtimeType == other.runtimeType &&
          chunkId == other.chunkId;

  @override
  int get hashCode => chunkId.hashCode;
}

/// A single AI interaction (user prompt + assistant response) within a session.
@immutable
class AiMessage {
  const AiMessage({
    required this.id,
    required this.sessionId,
    required this.role,
    required this.content,
    required this.createdAt,
    this.citations = const [],
    this.tokensUsed,
  });

  final String id;
  final String sessionId;
  final String role; // 'user' | 'assistant'
  final String content;
  final DateTime createdAt;
  final List<Citation> citations;
  final int? tokensUsed;

  bool get isAssistant => role == 'assistant';
  bool get isUser => role == 'user';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AiMessage && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}

/// A collection of AI messages related to a document or topic.
@immutable
class AiSession {
  const AiSession({
    required this.id,
    required this.userId,
    required this.sessionType,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.documentId,
    this.courseId,
    this.messages = const [],
    this.totalTokensUsed = 0,
  });

  final String id;
  final String userId;
  final SessionType sessionType;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? documentId;
  final String? courseId;
  final List<AiMessage> messages;
  final int totalTokensUsed;

  AiSession copyWith({
    String? id,
    String? userId,
    SessionType? sessionType,
    String? title,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? documentId,
    String? courseId,
    List<AiMessage>? messages,
    int? totalTokensUsed,
  }) {
    return AiSession(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      sessionType: sessionType ?? this.sessionType,
      title: title ?? this.title,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      documentId: documentId ?? this.documentId,
      courseId: courseId ?? this.courseId,
      messages: messages ?? this.messages,
      totalTokensUsed: totalTokensUsed ?? this.totalTokensUsed,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AiSession && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
