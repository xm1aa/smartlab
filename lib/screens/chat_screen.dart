import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../config/theme.dart';
import '../models/chat_message.dart';
import '../models/test_entry.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../services/firebase_service.dart';
import '../widgets/ui.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  List<TestEntry> _analyses = [];
  Stream<List<ChatMessage>>? _messages;
  bool _loading = true;
  bool _sending = false;
  String? _error;
  ({String question, String? messageId})? _failedSend;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    final userId = context.read<AuthProvider>().currentUser?.id;
    if (userId == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final firebase = context.read<FirebaseService>();
    try {
      final analyses = await firebase.getRecentAnalyzedTestEntries(userId);
      if (!mounted) return;
      setState(() {
        _analyses = analyses;
        _messages = firebase.watchChatMessages(userId);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error =
            'Could not load your saved results. Check your connection and retry.';
      });
    }
  }

  Future<void> _send({bool retry = false}) async {
    final failedSend = retry ? _failedSend : null;
    final question = (failedSend?.question ?? _controller.text).trim();
    final userId = context.read<AuthProvider>().currentUser?.id;
    if (question.isEmpty || userId == null || _sending) return;

    if (!retry) _controller.clear();
    setState(() {
      _sending = true;
      _error = null;
      _failedSend = null;
    });

    final firebase = context.read<FirebaseService>();
    final api = context.read<ApiService>();
    var messageId = failedSend?.messageId;
    try {
      if (messageId == null) {
        final saved = await firebase.saveChatMessage(
          userId: userId,
          role: 'user',
          content: question,
        );
        messageId = saved.id;
      }
      final history = await firebase.getRecentChatMessages(userId);
      final answer = await api.chat(
        question: question,
        analyses: _analyses,
        history: history.where((message) => message.id != messageId).toList(),
      );
      await firebase.saveChatMessage(
        userId: userId,
        role: 'assistant',
        content: answer,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _failedSend = (question: question, messageId: messageId);
      });
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _buildChatBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_analyses.isNotEmpty) return _buildConversation();
    if (_error != null) {
      return Center(
        child: TextButton(
          onPressed: _load,
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      );
    }
    return _EmptyChat(onRetry: _load);
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      showNav: false,
      body: Column(
        children: [
          const PageHeader(
            title: 'AI Recommendation Chat',
            subtitle: 'Ask about your saved test results',
          ),
          Expanded(child: _buildChatBody()),
          if (!_loading && _analyses.isNotEmpty) _buildComposer(),
        ],
      ),
    );
  }

  Widget _buildConversation() {
    return StreamBuilder<List<ChatMessage>>(
      stream: _messages,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Could not load the chat history.'));
        }
        final messages = snapshot.data ?? [];
        _scrollToBottom();
        return ListView(
          controller: _scrollController,
          padding: const EdgeInsets.all(20),
          children: [
            const _ChatIntroduction(),
            const SizedBox(height: 16),
            for (final message in messages) ...[
              _MessageBubble(message: message),
              const SizedBox(height: 10),
            ],
            if (_sending) const _ThinkingBubble(),
          ],
        );
      },
    );
  }

  Widget _buildComposer() {
    return Material(
      color: Colors.white,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Tw.red100,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: Tw.red600),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(_error!,
                            style: const TextStyle(color: Tw.red600)),
                      ),
                      if (_failedSend != null)
                        TextButton(
                          onPressed: _sending ? null : () => _send(retry: true),
                          child: const Text('Retry'),
                        ),
                    ],
                  ),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      enabled: !_sending,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 2000,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: 'Ask about your recommendations...',
                        counterText: '',
                        filled: true,
                        fillColor: Tw.gray50,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: const BorderSide(color: Tw.gray200),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  IconButton.filled(
                    onPressed: _sending ? null : _send,
                    tooltip: 'Send',
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChatIntroduction extends StatelessWidget {
  const _ChatIntroduction();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Tw.blue100,
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.auto_awesome, color: Tw.blue600),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'I can discuss recommendations from your 10 most recent saved analyses. '
              'Mention a test name or date when asking about an older result. '
              'This chat provides educational information and is not a medical diagnosis.',
              style: TextStyle(color: Tw.gray900, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final ChatMessage message;

  const _MessageBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == 'user';
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: isUser ? Tw.blue600 : Colors.white,
            border: isUser ? null : Border.all(color: Tw.gray200),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            message.content,
            style: TextStyle(
              color: isUser ? Colors.white : Tw.gray900,
              height: 1.4,
            ),
          ),
        ),
      ),
    );
  }
}

class _ThinkingBubble extends StatelessWidget {
  const _ThinkingBubble();

  @override
  Widget build(BuildContext context) {
    return const Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.all(12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 10),
            Text('Reviewing your saved results...'),
          ],
        ),
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  final Future<void> Function() onRetry;

  const _EmptyChat({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.chat_bubble_outline, size: 56, color: Tw.gray400),
            const SizedBox(height: 16),
            const Text('No analyzed tests yet',
                style: TextStyle(fontSize: 20, color: Tw.gray900)),
            const SizedBox(height: 8),
            const Text(
              'Create a test first so the AI can discuss recommendations from your saved results.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Tw.muted),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => context.go('/home/new-test'),
              icon: const Icon(Icons.science_outlined),
              label: const Text('Create New Test'),
            ),
            TextButton(onPressed: onRetry, child: const Text('Reload')),
          ],
        ),
      ),
    );
  }
}
