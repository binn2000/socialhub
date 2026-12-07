import 'package:flutter/material.dart';
import 'package:flutter_learning/data/chat_video.dart';
import 'package:flutter_learning/theme/app_tokens.dart';

/// A YouTube video inside a chat bubble: the still, the title, and a tap
/// plays it. The picture comes from the checked id only (see chat_video.dart).
class VideoMessageCard extends StatelessWidget {
  final VideoMessage video;
  final bool isMine;
  final VoidCallback onTap;

  const VideoMessageCard({
    super.key,
    required this.video,
    required this.isMine,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final thumbnail = videoThumbnailUrl(video.id);
    final textColor = isMine ? colorScheme.onPrimary : colorScheme.onSurface;
    return Semantics(
      button: true,
      label: 'Phát video: ${video.title}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: Container(
          width: 240,
          decoration: BoxDecoration(
            color: isMine
                ? Colors.white.withValues(alpha: 0.15)
                : colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(
                      color: Colors.black26,
                      child: thumbnail == null
                          ? null
                          : Image.network(
                              thumbnail,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const SizedBox(),
                            ),
                    ),
                    const Center(
                      child: Icon(
                        Icons.play_circle_fill_rounded,
                        size: 46,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      video.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'YouTube',
                      style: TextStyle(
                        fontSize: 11,
                        color: textColor.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
