// One message in the chat screen
class ChatMessage {
  final String id;
  // 'user' or 'assistant'
  final String role;
  final String content;
  final DateTime createdAt;

  ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.createdAt,
  });

  // Build a message from the data saved in Firestore
  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        id: json['id'] as String,
        role: json['role'] as String,
        content: json['content'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );

  // Convert to a map so we can save it in Firestore
  Map<String, dynamic> toJson() => {
        'id': id,
        'role': role,
        'content': content,
        'createdAt': createdAt.toIso8601String(),
      };

  // Only what the server needs for the chat request
  Map<String, String> toApiJson() => {
        'role': role,
        'content': content,
      };
}
