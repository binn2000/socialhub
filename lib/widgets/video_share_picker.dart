import 'package:flutter/material.dart';
import 'package:flutter_learning/data/chat_video.dart';
import 'package:flutter_learning/models/message.dart';
import 'package:flutter_learning/models/youtube_video.dart';
import 'package:flutter_learning/widgets/user_avatar.dart';

/// Who may receive a shared video, set by [MainScreen] when the app has a
/// server (the mock app has no chats to send to). The share sheet uses it for
/// "Gửi cho bạn bè"; without it the sheet only copies the link.
class VideoShare {
  static void Function(BuildContext context, YoutubeVideo video)? handler;
}

/// A sheet to send [video] to one or more conversations as a video card
/// (see chat_video.dart), with an optional note. [onSend] gets the
/// conversation id and the message text.
Future<void> showVideoSharePicker(
  BuildContext context, {
  required YoutubeVideo video,
  required List<Conversation> conversations,
  required void Function(String conversationId, String text) onSend,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => _VideoSharePicker(
      video: video,
      conversations: conversations,
      onSend: onSend,
    ),
  );
}

class _VideoSharePicker extends StatefulWidget {
  final YoutubeVideo video;
  final List<Conversation> conversations;
  final void Function(String conversationId, String text) onSend;

  const _VideoSharePicker({
    required this.video,
    required this.conversations,
    required this.onSend,
  });

  @override
  State<_VideoSharePicker> createState() => _VideoSharePickerState();
}

class _VideoSharePickerState extends State<_VideoSharePicker> {
  final _note = TextEditingController();
  final _search = TextEditingController();
  final Set<String> _sent = {};

  @override
  void dispose() {
    _note.dispose();
    _search.dispose();
    super.dispose();
  }

  void _send(Conversation conversation) {
    if (_sent.contains(conversation.id)) return;
    widget.onSend(
      conversation.id,
      buildVideoMessage(widget.video, note: _note.text),
    );
    setState(() => _sent.add(conversation.id));
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final query = _search.text.trim().toLowerCase();
    final shown = [
      for (final c in widget.conversations)
        if (query.isEmpty ||
            c.user.name.toLowerCase().contains(query) ||
            c.user.username.toLowerCase().contains(query))
          c,
    ];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.8,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    const Icon(Icons.send_rounded, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Gửi video cho bạn bè',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  widget.video.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colorScheme.onSurfaceVariant),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: _note,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    hintText: 'Thêm lời nhắn kèm theo (tùy chọn)',
                    isDense: true,
                    counterText: '',
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Tìm người nhận',
                    prefixIcon: Icon(Icons.search_rounded),
                    isDense: true,
                  ),
                ),
              ),
              Flexible(
                child: shown.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          widget.conversations.isEmpty
                              ? 'Bạn chưa có cuộc trò chuyện nào. Hãy nhắn tin cho một người bạn trước.'
                              : 'Không tìm thấy cuộc trò chuyện nào.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colorScheme.onSurfaceVariant),
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: shown.length,
                        itemBuilder: (context, index) {
                          final c = shown[index];
                          final sent = _sent.contains(c.id);
                          return ListTile(
                            leading: UserAvatar(
                              imageUrl: c.user.avatarUrl,
                              radius: 20,
                            ),
                            title: Text(
                              c.user.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(c.user.username),
                            trailing: sent
                                ? const Text('Đã gửi')
                                : FilledButton.tonal(
                                    onPressed: () => _send(c),
                                    child: const Text('Gửi'),
                                  ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
