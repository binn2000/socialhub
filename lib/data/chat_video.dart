import 'package:flutter_learning/models/youtube_video.dart';

/// A YouTube video shared in a chat travels as plain text, like replies and
/// stickers:
///
///     [video:<11-character id>:<title>]
///     <optional note>
///
/// Only the id and the title are in the message; the still picture is built
/// from the checked id and the player is YouTube's own embed, so a message
/// cannot make a friend's phone open an address the sender chose.
/// Same format as the web (`web/src/lib/chat-video.ts`).
class VideoMessage {
  final String id;
  final String title;
  final String note;

  const VideoMessage({required this.id, required this.title, this.note = ''});

  /// The video as the player needs it.
  YoutubeVideo get video => YoutubeVideo(
    id: id,
    title: title,
    channelTitle: 'YouTube',
    thumbnailUrl: videoThumbnailUrl(id),
  );
}

const _maxTitle = 100;

/// A title that fits inside the brackets: no line breaks, no "[" or "]", at
/// most 100 characters.
String cleanVideoTitle(String title) {
  final flat = title
      .replaceAll(RegExp(r'[\r\n\[\]]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (flat.length <= _maxTitle) return flat;
  return '${flat.substring(0, _maxTitle - 1).trimRight()}…';
}

String buildVideoMessage(YoutubeVideo video, {String note = ''}) {
  if (!YoutubeVideo.isValidId(video.id)) {
    throw ArgumentError.value(video.id, 'video.id', 'not a YouTube video id');
  }
  final title = cleanVideoTitle(video.title);
  final head = '[video:${video.id}:${title.isEmpty ? 'Video YouTube' : title}]';
  final written = note.trim();
  return written.isEmpty ? head : '$head\n$written';
}

final _pattern = RegExp(
  r'^\[video:([A-Za-z0-9_-]{11}):([^\]\n]*)\](?:\n([\s\S]*))?$',
);

/// Reads a video message, or null when the text is not one (or the id is not
/// a real id).
VideoMessage? parseVideoMessage(String? text) {
  if (text == null || text.isEmpty) return null;
  final match = _pattern.firstMatch(text);
  if (match == null) return null;
  final title = (match.group(2) ?? '').trim();
  return VideoMessage(
    id: match.group(1)!,
    title: title.isEmpty ? 'Video YouTube' : title,
    note: (match.group(3) ?? '').trim(),
  );
}

/// The still picture of a video, from the id only; null for anything that is
/// not a real id.
String? videoThumbnailUrl(String id) => YoutubeVideo.isValidId(id)
    ? 'https://i.ytimg.com/vi/$id/mqdefault.jpg'
    : null;
