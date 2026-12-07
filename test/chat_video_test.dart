import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_learning/data/chat_stickers.dart';
import 'package:flutter_learning/data/chat_video.dart';
import 'package:flutter_learning/models/message.dart';
import 'package:flutter_learning/data/mock_data.dart';
import 'package:flutter_learning/models/youtube_video.dart';
import 'package:flutter_learning/utils/chat_search.dart';
import 'package:flutter_learning/widgets/video_message_card.dart';
import 'package:flutter_learning/widgets/video_share_picker.dart';

const _id = 'dQw4w9WgXcQ';
const _video = YoutubeVideo(id: _id, title: 'Bài hát hay', channelTitle: 'K');

void main() {
  group('video message format (same as the web)', () {
    test('builds and reads a message with and without a note', () {
      expect(buildVideoMessage(_video), '[video:$_id:Bài hát hay]');
      final withNote = buildVideoMessage(
        const YoutubeVideo(
          id: _id,
          title: 'Tiêu đề: hai chấm',
          channelTitle: 'K',
        ),
        note: 'Xem đi nhé!\nHay lắm',
      );
      final parsed = parseVideoMessage(withNote)!;
      expect(parsed.id, _id);
      expect(parsed.title, 'Tiêu đề: hai chấm');
      expect(parsed.note, 'Xem đi nhé!\nHay lắm');
    });

    test('a title cannot break out of the brackets', () {
      expect(cleanVideoTitle('a]b[c\nd'), 'a b c d');
      expect(cleanVideoTitle('x' * 300).length, lessThanOrEqualTo(100));
      final tricky = buildVideoMessage(
        const YoutubeVideo(
          id: _id,
          title: 'a] [video:aaaaaaaaaaa:evil',
          channelTitle: 'K',
        ),
      );
      expect(parseVideoMessage(tricky)!.id, _id);
    });

    test('anything that is not a real id is refused', () {
      expect(
        () => buildVideoMessage(
          const YoutubeVideo(id: 'short', title: 'x', channelTitle: 'K'),
        ),
        throwsArgumentError,
      );
      expect(parseVideoMessage('[video:short:x]'), isNull);
      expect(parseVideoMessage('[video:../../evil1:x]'), isNull);
      expect(parseVideoMessage('[video:$_id:x] trailing'), isNull);
      expect(parseVideoMessage('hello'), isNull);
      expect(videoThumbnailUrl('javascript:alert(1)'), isNull);
      expect(
        videoThumbnailUrl(_id),
        'https://i.ytimg.com/vi/$_id/mqdefault.jpg',
      );
    });

    test('lists and search show the title, not the wrapper', () {
      expect(
        formatMessagePreview('[video:$_id:Bài hát hay]'),
        '🎬 Bài hát hay',
      );
      expect(
        formatMessagePreview('[video:$_id:Bài hát hay]\nNghe đi'),
        '🎬 Bài hát hay',
      );
      const message = ChatMessage(
        id: 'm',
        senderId: 'u',
        text: '[video:$_id:Bài hát hay]\nNghe đi',
        time: '1',
      );
      expect(messageMatches(message, 'bai hat'), isTrue);
      expect(messageMatches(message, 'nghe'), isTrue);
      expect(messageMatches(message, 'video'), isFalse);
    });
  });

  testWidgets('a video card shows the title and plays on tap', (tester) async {
    var played = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VideoMessageCard(
            video: const VideoMessage(id: _id, title: 'Bài hát hay'),
            isMine: false,
            onTap: () => played++,
          ),
        ),
      ),
    );
    expect(find.text('Bài hát hay'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Phát video: Bài hát hay'));
    expect(played, 1);
  });

  testWidgets('the share picker sends the card with the note once per chat', (
    tester,
  ) async {
    final sent = <String>[];
    final friend = mockUsers[1];
    final chat = Conversation(
      id: 'c1',
      user: friend,
      lastMessage: '',
      time: '',
      unreadCount: 0,
      messages: const [],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showVideoSharePicker(
                context,
                video: _video,
                conversations: [chat],
                onSend: (id, text) => sent.add('$id|$text'),
              ),
              child: const Text('mở'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Hay lắm');
    await tester.tap(find.widgetWithText(FilledButton, 'Gửi'));
    await tester.pump();
    // A second tap does nothing: it already says "Đã gửi".
    expect(find.text('Đã gửi'), findsOneWidget);

    expect(sent, ['c1|[video:$_id:Bài hát hay]\nHay lắm']);
  });
}
