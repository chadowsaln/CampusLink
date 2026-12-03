import 'package:meta/meta.dart';

enum ChatMessageType {
  text,
  file,
  image,
  system;

  static ChatMessageType fromString(String? raw) {
    return switch (raw) {
      'file' => ChatMessageType.file,
      'image' => ChatMessageType.image,
      'system' => ChatMessageType.system,
      _ => ChatMessageType.text,
    };
  }
}

@immutable
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.content,
    required this.createdAt,
    this.senderName,
    this.messageType = ChatMessageType.text,
    this.attachmentPath,
    this.replyToId,
    this.updatedAt,
    this.isDeleted = false,
  });

  final String id;
  final String conversationId;
  final String senderId;
  final String? senderName;
  final String content;
  final ChatMessageType messageType;
  final String? attachmentPath;
  final String? replyToId;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final bool isDeleted;

  factory ChatMessage.fromJson(Map<String, Object?> json) {
    return ChatMessage(
      id: (json['id'] as String?) ?? '',
      conversationId: (json['conversation_id'] as String?) ?? '',
      senderId: (json['sender_id'] as String?) ?? '',
      senderName: json['sender_name'] as String?,
      content: (json['content'] as String?) ?? '',
      messageType: ChatMessageType.fromString(json['message_type'] as String?),
      attachmentPath: json['attachment_path'] as String?,
      replyToId: json['reply_to_id'] as String?,
      createdAt:
          DateTime.tryParse((json['created_at'] as String?) ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      updatedAt: DateTime.tryParse(
        (json['updated_at'] as String?) ?? '',
      )?.toUtc(),
      isDeleted: (json['is_deleted'] as bool?) ?? false,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'conversation_id': conversationId,
    'sender_id': senderId,
    'sender_name': senderName,
    'content': content,
    'message_type': messageType.name,
    'attachment_path': attachmentPath,
    'reply_to_id': replyToId,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt?.toUtc().toIso8601String(),
    'is_deleted': isDeleted,
  };
}
