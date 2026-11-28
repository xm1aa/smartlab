import 'package:flutter_test/flutter_test.dart';
import 'package:smartlab/models/chat_message.dart';

void main() {
  test('chat messages keep their role, content, and timestamp', () {
    final createdAt = DateTime.utc(2026, 11, 18, 10, 30);
    final message = ChatMessage(
      id: 'message-1',
      role: 'user',
      content: 'What should I eat based on my latest result?',
      createdAt: createdAt,
    );

    final restored = ChatMessage.fromJson(message.toJson());

    expect(restored.id, message.id);
    expect(restored.role, 'user');
    expect(restored.content, message.content);
    expect(restored.createdAt, createdAt);
    expect(restored.toApiJson(), {
      'role': 'user',
      'content': 'What should I eat based on my latest result?',
    });
  });
}
