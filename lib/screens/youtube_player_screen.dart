import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_learning/models/youtube_video.dart';
import 'package:flutter_learning/widgets/youtube_videos_view.dart'
    show showYoutubeVideoShareSheet;
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

const MethodChannel _kPipChannel = MethodChannel('socialhub/pip');

/// The player settings used everywhere in the app.
YoutubePlayerController createYoutubeController(
  String videoId, {
  double startSeconds = 0,
}) => YoutubePlayerController.fromVideoId(
  videoId: videoId,
  autoPlay: true,
  startSeconds: startSeconds > 1 ? startSeconds : null,
  params: const YoutubePlayerParams(
    showFullscreenButton: true,
    strictRelatedVideos: true,
  ),
);

/// Where the player is now; 0 when it cannot say (not loaded yet, error).
Future<double> currentSecondsOf(YoutubePlayerController controller) async {
  try {
    return await controller.currentTime.timeout(const Duration(seconds: 1));
  } catch (_) {
    return 0;
  }
}

/// What the full-screen player needs to continue what the mini-player played.
class MiniPlayerResume {
  final YoutubeVideo video;
  final List<YoutubeVideo> playlist;
  final VoidCallback? onOpenMessages;
  final double positionSeconds;

  const MiniPlayerResume({
    required this.video,
    required this.playlist,
    required this.onOpenMessages,
    required this.positionSeconds,
  });
}

/// Manages the in-app floating mini-player state across all tabs of SocialHub.
class YoutubeMiniPlayerController extends ChangeNotifier {
  static final YoutubeMiniPlayerController instance =
      YoutubeMiniPlayerController._();

  YoutubeMiniPlayerController._();

  YoutubeVideo? _video;
  List<YoutubeVideo> _playlist = const [];
  YoutubePlayerController? _controller;
  VoidCallback? _onOpenMessages;

  YoutubeVideo? get video => _video;
  List<YoutubeVideo> get playlist => _playlist;
  YoutubePlayerController? get controller => _controller;
  VoidCallback? get onOpenMessages => _onOpenMessages;
  bool get isActive => _video != null && _controller != null;

  int get currentIndex =>
      _video == null ? -1 : _playlist.indexWhere((v) => v.id == _video!.id);

  bool get hasNext => currentIndex >= 0 && currentIndex < _playlist.length - 1;

  bool get hasPrev => currentIndex > 0;

  /// Starts the floating mini-player at [startSeconds] with its OWN player.
  ///
  /// The player controller is never handed from the full screen to the overlay
  /// (or back): every `YoutubePlayer` widget reloads the web page of the
  /// controller it is given, so two widgets sharing one controller fight over
  /// the same web view (blank or crashing player) and the video would restart
  /// from its first video anyway. A new controller that starts at the saved
  /// time costs a short re-buffer and is reliable.
  void minimize({
    required YoutubeVideo video,
    required List<YoutubeVideo> playlist,
    double startSeconds = 0,
    VoidCallback? onOpenMessages,
  }) {
    _controller?.close();
    _video = video;
    _playlist = playlist.isEmpty ? [video] : playlist;
    _controller = createYoutubeController(video.id, startSeconds: startSeconds);
    _onOpenMessages = onOpenMessages;
    notifyListeners();
  }

  /// Stops the overlay and returns where it was, to continue full screen.
  Future<MiniPlayerResume?> takeForFullScreen() async {
    final ctrl = _controller;
    final video = _video;
    if (ctrl == null || video == null) return null;
    final resume = MiniPlayerResume(
      video: video,
      playlist: _playlist,
      onOpenMessages: _onOpenMessages,
      positionSeconds: await currentSecondsOf(ctrl),
    );
    close();
    return resume;
  }

  void playNext() {
    if (!hasNext || _controller == null) return;
    final next = _playlist[currentIndex + 1];
    _video = next;
    _controller!.loadVideoById(videoId: next.id);
    notifyListeners();
  }

  void playPrev() {
    if (!hasPrev || _controller == null) return;
    final prev = _playlist[currentIndex - 1];
    _video = prev;
    _controller!.loadVideoById(videoId: prev.id);
    notifyListeners();
  }

  void close() {
    final ctrl = _controller;
    _video = null;
    _playlist = const [];
    _controller = null;
    _onOpenMessages = null;
    notifyListeners();
    ctrl?.close();
  }
}

/// Floating in-app mini-player overlay displayed above the bottom navigation
/// bar so users can continue watching while switching between tabs.
class YoutubeMiniPlayerOverlay extends StatefulWidget {
  const YoutubeMiniPlayerOverlay({super.key});

  @override
  State<YoutubeMiniPlayerOverlay> createState() =>
      _YoutubeMiniPlayerOverlayState();
}

class _YoutubeMiniPlayerOverlayState extends State<YoutubeMiniPlayerOverlay> {
  double _bottomOffset = 12;

  Future<void> _expandToFullScreen(BuildContext context) async {
    final navigator = Navigator.of(context);
    final resume = await YoutubeMiniPlayerController.instance
        .takeForFullScreen();
    if (resume == null) return;
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => YoutubePlayerScreen(
          video: resume.video,
          relatedVideos: resume.playlist,
          onOpenMessages: resume.onOpenMessages,
          startSeconds: resume.positionSeconds,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: YoutubeMiniPlayerController.instance,
      builder: (context, _) {
        final mini = YoutubeMiniPlayerController.instance;
        final video = mini.video;
        final controller = mini.controller;
        if (video == null || controller == null) {
          return const SizedBox.shrink();
        }

        final colorScheme = Theme.of(context).colorScheme;
        final maxBottom = (MediaQuery.sizeOf(context).height - 240).clamp(
          12.0,
          500.0,
        );

        return Positioned(
          left: 12,
          right: 12,
          bottom: _bottomOffset.clamp(12.0, maxBottom),
          child: GestureDetector(
            onVerticalDragUpdate: (details) {
              setState(() {
                _bottomOffset = (_bottomOffset - details.delta.dy).clamp(
                  12.0,
                  maxBottom,
                );
              });
            },
            child: Material(
              elevation: 10,
              shadowColor: Colors.black54,
              borderRadius: BorderRadius.circular(16),
              color: colorScheme.surfaceContainerHigh,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _expandToFullScreen(context),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: 136,
                          height: 76,
                          child: YoutubePlayer(controller: controller),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              video.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              video.channelTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (mini.hasNext)
                        IconButton(
                          onPressed: mini.playNext,
                          tooltip: 'Video tiếp theo',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.skip_next_rounded, size: 20),
                        ),
                      IconButton(
                        onPressed: () => _expandToFullScreen(context),
                        tooltip: 'Phóng to trình phát',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.open_in_full_rounded, size: 18),
                      ),
                      IconButton(
                        onPressed: mini.close,
                        tooltip: 'Đóng trình phát thu nhỏ',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Plays a YouTube video with YouTube's own embedded player (nothing is
/// downloaded), along with channel info, quick actions, in-app mini-player
/// minimize, OS-level Picture-in-Picture, and an "Up Next" playlist queue.
class YoutubePlayerScreen extends StatefulWidget {
  final YoutubeVideo video;
  final List<YoutubeVideo> relatedVideos;
  final VoidCallback? onOpenMessages;
  final double startSeconds;

  const YoutubePlayerScreen({
    super.key,
    required this.video,
    this.relatedVideos = const [],
    this.onOpenMessages,
    this.startSeconds = 0,
  });

  @override
  State<YoutubePlayerScreen> createState() => _YoutubePlayerScreenState();
}

class _YoutubePlayerScreenState extends State<YoutubePlayerScreen> {
  late final YoutubePlayerController _controller;
  late YoutubeVideo _currentVideo;
  // One widget instance for both layouts (normal and the small Picture-in-
  // Picture window): without the key Flutter would build a second YoutubePlayer,
  // which reloads the web page and restarts the video.
  final GlobalKey _playerKey = GlobalKey();
  bool _minimizing = false;
  bool _isInOsPipMode = false;

  bool get _supportsOsPip =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    // Close any previous mini-player if a brand new video is opened
    if (YoutubeMiniPlayerController.instance.isActive) {
      YoutubeMiniPlayerController.instance.close();
    }

    _currentVideo = widget.video;
    _controller = createYoutubeController(
      _currentVideo.id,
      startSeconds: widget.startSeconds,
    );

    if (_supportsOsPip) {
      _kPipChannel.setMethodCallHandler(_handlePipCallback);
      _setAutoPip(true);
    }
  }

  Future<dynamic> _handlePipCallback(MethodCall call) async {
    if (call.method == 'onPipChanged' && mounted) {
      setState(() {
        _isInOsPipMode = call.arguments == true;
      });
    }
  }

  Future<void> _setAutoPip(bool enabled) async {
    if (!_supportsOsPip) return;
    try {
      await _kPipChannel.invokeMethod<bool>('setAutoPip', {'enabled': enabled});
    } on MissingPluginException {
      // Ignored in tests or unsupported platforms
    } on PlatformException {
      // Ignored
    }
  }

  Future<void> _enterOsPip() async {
    if (!_supportsOsPip) return;
    try {
      final ok = await _kPipChannel.invokeMethod<bool>('enterPip');
      if (ok == true && mounted) {
        setState(() => _isInOsPipMode = true);
      }
    } on MissingPluginException {
      // Ignored
    } on PlatformException {
      // Ignored
    }
  }

  Future<void> _minimizeToInAppOverlay() async {
    if (_minimizing) return;
    _minimizing = true;
    _setAutoPip(false);
    final position = await currentSecondsOf(_controller);
    if (!mounted) return;
    YoutubeMiniPlayerController.instance.minimize(
      video: _currentVideo,
      playlist: _playlist,
      startSeconds: position,
      onOpenMessages: widget.onOpenMessages,
    );
    // dispose() stops this screen's own player.
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    if (_supportsOsPip) {
      _setAutoPip(false);
      _kPipChannel.setMethodCallHandler(null);
    }
    _controller.close();
    super.dispose();
  }

  List<YoutubeVideo> get _playlist {
    if (widget.relatedVideos.isEmpty) return [_currentVideo];
    final hasCurrent = widget.relatedVideos.any(
      (v) => v.id == _currentVideo.id,
    );
    return hasCurrent
        ? widget.relatedVideos
        : [_currentVideo, ...widget.relatedVideos];
  }

  int get _currentIndex =>
      _playlist.indexWhere((v) => v.id == _currentVideo.id);

  bool get _hasPrev => _currentIndex > 0;
  bool get _hasNext =>
      _currentIndex >= 0 && _currentIndex < _playlist.length - 1;

  void _switchVideo(YoutubeVideo next) {
    if (next.id == _currentVideo.id) return;
    setState(() {
      _currentVideo = next;
    });
    _controller.loadVideoById(videoId: next.id);
  }

  Future<void> _copyLink() async {
    final url = 'https://www.youtube.com/watch?v=${_currentVideo.id}';
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Đã sao chép liên kết video vào bộ nhớ tạm'),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final isCompactPipWindow = _isInOsPipMode || screenSize.height < 280;

    // When in OS-level Picture-in-Picture mode (outside the app), render only
    // the clean 16:9 YouTube player filling the floating window.
    if (isCompactPipWindow) {
      return YoutubePlayerControllerProvider(
        controller: _controller,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Center(
            child: YoutubePlayer(key: _playerKey, controller: _controller),
          ),
        ),
      );
    }

    final colorScheme = Theme.of(context).colorScheme;
    final playlist = _playlist;
    final channelInitial = _currentVideo.channelTitle.trim().isEmpty
        ? 'Y'
        : _currentVideo.channelTitle.trim().characters.first.toUpperCase();

    return YoutubePlayerControllerProvider(
      controller: _controller,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            onPressed: _minimizeToInAppOverlay,
            tooltip: 'Thu nhỏ để lướt tiếp trong ứng dụng',
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 28),
          ),
          title: Text(
            _currentVideo.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16),
          ),
          actions: [
            IconButton(
              onPressed: _minimizeToInAppOverlay,
              tooltip: 'Thu nhỏ trong ứng dụng',
              icon: const Icon(Icons.picture_in_picture_alt_rounded),
            ),
            if (_supportsOsPip)
              IconButton(
                onPressed: _enterOsPip,
                tooltip: 'Cửa sổ nổi ngoài màn hình chính (PiP)',
                icon: const Icon(Icons.branding_watermark_outlined),
              ),
            IconButton(
              onPressed: () => showYoutubeVideoShareSheet(
                context,
                video: _currentVideo,
                onOpenMessages: widget.onOpenMessages == null
                    ? null
                    : () async {
                        // Messages open on top only after this screen left,
                        // or its pop would close Messages instead.
                        await _minimizeToInAppOverlay();
                        widget.onOpenMessages!();
                      },
              ),
              tooltip: 'Chia sẻ video',
              icon: const Icon(Icons.share_outlined),
            ),
          ],
        ),
        body: Column(
          children: [
            YoutubePlayer(key: _playerKey, controller: _controller),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _currentVideo.title,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 18,
                              backgroundColor: colorScheme.primaryContainer,
                              foregroundColor: colorScheme.onPrimaryContainer,
                              child: Text(
                                channelInitial,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _currentVideo.channelTitle,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                    ),
                                  ),
                                  if (_currentVideo.durationLabel.isNotEmpty)
                                    Text(
                                      'Thời lượng: ${_currentVideo.durationLabel}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              FilledButton.tonalIcon(
                                onPressed: _minimizeToInAppOverlay,
                                icon: const Icon(
                                  Icons.picture_in_picture_alt_rounded,
                                  size: 17,
                                ),
                                label: const Text('Thu nhỏ'),
                              ),
                              if (_supportsOsPip) ...[
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  onPressed: _enterOsPip,
                                  icon: const Icon(
                                    Icons.open_in_new_rounded,
                                    size: 17,
                                  ),
                                  label: const Text('Nổi ngoài App'),
                                ),
                              ],
                              const SizedBox(width: 8),
                              FilledButton.tonalIcon(
                                onPressed: () => showYoutubeVideoShareSheet(
                                  context,
                                  video: _currentVideo,
                                  onOpenMessages: widget.onOpenMessages == null
                                      ? null
                                      : () async {
                                          await _minimizeToInAppOverlay();
                                          widget.onOpenMessages!();
                                        },
                                ),
                                icon: const Icon(Icons.send_rounded, size: 17),
                                label: const Text('Gửi bạn bè'),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                onPressed: _copyLink,
                                icon: const Icon(Icons.link_rounded, size: 17),
                                label: const Text('Sao chép link'),
                              ),
                              if (playlist.length > 1) ...[
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  onPressed: _hasPrev
                                      ? () => _switchVideo(
                                          playlist[_currentIndex - 1],
                                        )
                                      : null,
                                  icon: const Icon(
                                    Icons.skip_previous_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Trước'),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  onPressed: _hasNext
                                      ? () => _switchVideo(
                                          playlist[_currentIndex + 1],
                                        )
                                      : null,
                                  icon: const Icon(
                                    Icons.skip_next_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Tiếp theo'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (playlist.length > 1) ...[
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                      child: Row(
                        children: [
                          Icon(
                            Icons.playlist_play_rounded,
                            size: 20,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            'Danh sách phát tiếp theo',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${playlist.length}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: colorScheme.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    for (var i = 0; i < playlist.length; i++)
                      _UpNextTile(
                        video: playlist[i],
                        index: i + 1,
                        isPlaying: playlist[i].id == _currentVideo.id,
                        onTap: () => _switchVideo(playlist[i]),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UpNextTile extends StatelessWidget {
  final YoutubeVideo video;
  final int index;
  final bool isPlaying;
  final VoidCallback onTap;

  const _UpNextTile({
    required this.video,
    required this.index,
    required this.isPlaying,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final duration = video.durationLabel;

    return InkWell(
      onTap: onTap,
      child: Container(
        color: isPlaying
            ? colorScheme.primaryContainer.withValues(alpha: 0.35)
            : null,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            SizedBox(
              width: 22,
              child: isPlaying
                  ? Icon(
                      Icons.play_arrow_rounded,
                      size: 18,
                      color: colorScheme.primary,
                    )
                  : Text(
                      '$index',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 112,
                height: 63,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(
                      color: colorScheme.surfaceContainerHighest,
                      child: video.thumbnailUrl == null
                          ? null
                          : Image.network(
                              video.thumbnailUrl!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const SizedBox(),
                            ),
                    ),
                    if (duration.isNotEmpty)
                      Positioned(
                        right: 4,
                        bottom: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black87,
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: Text(
                            duration,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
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
                      color: isPlaying
                          ? colorScheme.primary
                          : colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    video.channelTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
