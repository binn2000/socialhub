import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_learning/widgets/skeleton.dart';
import 'package:flutter/services.dart';
import 'package:flutter_learning/data/chat_stickers.dart';
import 'package:flutter_learning/data/quick_reactions.dart';
import 'package:flutter_learning/models/friend_request.dart';
import 'package:flutter_learning/models/message.dart';
import 'package:flutter_learning/models/notification.dart';
import 'package:flutter_learning/models/post.dart';
import 'package:flutter_learning/models/post_video.dart';
import 'package:flutter_learning/models/post_interactions.dart';
import 'package:flutter_learning/models/server_tab.dart';
import 'package:flutter_learning/models/story.dart';
import 'package:flutter_learning/models/music_track.dart';
import 'package:flutter_learning/models/user.dart';
import 'package:flutter_learning/models/user_note.dart';
import 'package:flutter_learning/screens/auth_screen.dart';
import 'package:flutter_learning/screens/create_post_screen.dart';
import 'package:flutter_learning/screens/chat_screen.dart';
import 'package:flutter_learning/screens/edit_profile_screen.dart';
import 'package:flutter_learning/screens/verify_email_screen.dart';
import 'package:flutter_learning/screens/explore_screen.dart';
import 'package:flutter_learning/screens/friends_screen.dart';
import 'package:flutter_learning/screens/home_screen.dart';
import 'package:flutter_learning/screens/messages_screen.dart';
import 'package:flutter_learning/screens/notifications_screen.dart';
import 'package:flutter_learning/screens/post_detail_screen.dart';
import 'package:flutter_learning/screens/profile_screen.dart';
import 'package:flutter_learning/screens/blocked_users_screen.dart';
import 'package:flutter_learning/screens/saved_posts_screen.dart';
import 'package:flutter_learning/screens/story_viewer_screen.dart';
import 'package:flutter_learning/screens/story_creator_screen.dart';
import 'package:flutter_learning/screens/user_profile_screen.dart';
import 'package:flutter_learning/models/youtube_video.dart';
import 'package:flutter_learning/screens/youtube_player_screen.dart'
    show YoutubeMiniPlayerOverlay;
import 'package:flutter_learning/widgets/video_share_picker.dart';
import 'package:flutter_learning/services/video_compressor.dart';
import 'package:flutter_learning/services/audio_preview.dart';
import 'package:flutter_learning/services/http_social_api.dart';
import 'package:flutter_learning/services/mock_social_api.dart';
import 'package:flutter_learning/services/photo_picker.dart';
import 'package:flutter_learning/services/api_mappers.dart' show privacyValue;
import 'package:flutter_learning/services/push_service.dart';
import 'package:flutter_learning/services/social_api.dart';
import 'package:flutter_learning/services/token_store.dart';
import 'package:flutter_learning/theme/app_theme.dart';
import 'package:flutter_learning/widgets/bottom_nav.dart';
import 'package:flutter_learning/widgets/follow_list_sheet.dart';

/// The server the app talks to. Builds use the test server by default, so a
/// plain `flutter build apk` can no longer produce the offline mock app by
/// mistake; override it with `--dart-define=API_BASE_URL=...`.
const _apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://imminent-ninetieth-stark.ngrok-free.dev/api/v1',
);

/// `--dart-define=USE_MOCK=true` runs the offline mock data on purpose.
const _useMock = bool.fromEnvironment('USE_MOCK');

void main() {
  final useServer = !_useMock && _apiBaseUrl.isNotEmpty;
  runApp(
    SocialHubApp(
      api: useServer
          ? HttpSocialApi(
              baseUrl: _apiBaseUrl,
              tokenStore: const SecureTokenStore(),
            )
          : null,
      push: useServer ? FirebasePushService() : null,
      audio: useServer ? JustAudioPreview() : null,
    ),
  );
}

/// How long a failed "next page" load waits before scrolling can retry it.
@visibleForTesting
Duration loadMoreRetryDelay = const Duration(seconds: 3);

class SocialHubApp extends StatefulWidget {
  /// The backend to use. Defaults to the offline mock.
  final SocialApi? api;

  /// Opens the photo library; tests replace it with a fake.
  final Future<String?> Function() pickPhoto;
  final Future<String?> Function() pickVideo;
  final Future<String> Function(String path) compressVideo;

  /// Push notifications. Defaults to none (the mock app and the tests).
  final PushService? push;

  /// Plays song previews. Defaults to silence (the mock app and the tests).
  final AudioPreview? audio;

  const SocialHubApp({
    super.key,
    this.api,
    this.pickPhoto = pickPhotoPath,
    this.pickVideo = pickVideoPath,
    this.compressVideo = compressVideoFile,
    this.push,
    this.audio,
  });

  @override
  State<SocialHubApp> createState() => _SocialHubAppState();
}

class _SocialHubAppState extends State<SocialHubApp> {
  PushService get _push => widget.push ?? const NoPushService();
  bool _isDarkMode = false;
  late final SocialApi _api = widget.api ?? MockSocialApi();
  UserModel? _user;
  bool _restoringSession = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    // The mock has a user right away; a server has to confirm the saved
    // session first.
    _user = _api.seedUser;
    if (_user == null) {
      _restoringSession = true;
      _restoreSession();
    }
  }

  Future<void> _restoreSession() async {
    try {
      final user = await _api.restoreSession();
      if (!mounted) return;
      setState(() {
        _user = user;
        _restoringSession = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _restoringSession = false;
        _notice = error.displayMessage;
      });
    }
  }

  Future<void> _signOut({String? notice}) async {
    // Stop pushes to this phone first; a dead session may refuse, which is fine.
    final pushToken = _push.token;
    if (pushToken != null) {
      try {
        await _api.unregisterDevice(pushToken);
      } on ApiException {
        // Nothing to do: the token is dropped from the phone below anyway.
      }
    }
    await _push.stop();
    await _api.logout();
    if (!mounted) return;
    setState(() {
      _user = null;
      _notice = notice;
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    return MaterialApp(
      title: 'SocialHub',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      themeMode: _isDarkMode ? ThemeMode.dark : ThemeMode.light,
      home: _restoringSession
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : user == null
          ? AuthScreen(
              api: _api,
              notice: _notice,
              onAuthenticated: (signedIn) => setState(() {
                _user = signedIn;
                _notice = null;
              }),
            )
          : MainScreen(
              // A new user gets a fresh MainScreen (and fresh state).
              key: ValueKey(user.id),
              api: _api,
              initialUser: user,
              pickPhoto: widget.pickPhoto,
              pickVideo: widget.pickVideo,
              compressVideo: widget.compressVideo,
              push: _push,
              audio: widget.audio ?? const NoAudioPreview(),
              onLogout: _signOut,
              isDarkMode: _isDarkMode,
              onToggleTheme: () => setState(() => _isDarkMode = !_isDarkMode),
            ),
    );
  }
}

class MainScreen extends StatefulWidget {
  final SocialApi api;
  final UserModel initialUser;
  final Future<String?> Function() pickPhoto;
  final Future<String?> Function() pickVideo;
  final Future<String> Function(String path) compressVideo;
  final PushService push;
  final AudioPreview audio;
  final Future<void> Function({String? notice}) onLogout;
  final bool isDarkMode;
  final VoidCallback onToggleTheme;

  const MainScreen({
    super.key,
    required this.api,
    required this.initialUser,
    required this.pickPhoto,
    required this.pickVideo,
    required this.compressVideo,
    this.push = const NoPushService(),
    this.audio = const NoAudioPreview(),
    required this.onLogout,
    required this.isDarkMode,
    required this.onToggleTheme,
  });

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  // With the mock these are filled from api.seed before the first frame; with
  // a server they start empty and api.load() fills them.
  int _selectedIndex = AppTab.home.index;
  List<Post> _posts = [];
  List<Story> _stories = [];
  late UserModel _currentUser = widget.initialUser;
  List<UserModel> _users = [];
  // Updated in place (not replaced) on purpose: an open ChatScreen keeps a
  // reference to this list and re-reads it after each message it sends.
  final List<Conversation> _conversations = [];

  // My note and my friends' notes. Updated in place, like [_conversations],
  // because the Messages screen is a separate route that keeps this list.
  final List<UserNote> _notes = [];
  List<SocialNotification> _notifications = [];
  // Session-only UI state for the Home post menu, keyed by post id.
  // Posts themselves stay in _posts; these sets only change how Home shows
  // them.
  final Set<String> _savedPostIds = {};
  final Set<String> _hiddenPostIds = {};
  // Ids of the posts Home shows. null = every post (the mock data).
  Set<String>? _feedPostIds;
  Set<String> _pendingFriendIds = {};
  List<FriendRequest> _friendRequests = [];
  // Stories already reported as seen, so each is sent to the server once.
  final Set<String> _reportedStoryIds = {};

  // Where each server list continues (null = nothing more). A reload bumps
  // _loadGeneration so a page that was still on its way is dropped.
  String? _feedCursor;
  String? _exploreCursor;
  String? _notificationsCursor;
  String? _usersCursor;
  final Set<String> _loadingMore = {};
  final Map<String, DateTime> _loadMoreFailedAt = {};
  int _loadGeneration = 0;

  bool _loading = false;
  String? _loadError;
  DateTime? _loadedAt;

  static const _refreshAfter = Duration(seconds: 15);
  static const _chatPollEvery = Duration(seconds: 4);

  // Polling (the server has no push): an open chat asks for newer messages,
  // an open Messages screen re-reads the conversation list.
  Timer? _chatTimer;
  bool _messagesOpen = false;
  Timer? _presenceTimer;
  Timer? _videoTimer;
  Timer? _inboxTimer;
  static const _presenceHeartbeatEvery = Duration(seconds: 45);
  static const _inboxPollEvery = Duration(seconds: 10);
  String? _openChatId;
  bool _pollingChat = false;
  // Messages being sent. Polling waits for them, otherwise it could return
  // our own message before the send's answer replaces the local copy.
  int _sendsInFlight = 0;
  // Bumped when the conversations change behind an open screen's back.
  final ValueNotifier<int> _chatChanges = ValueNotifier(0);

  /// Whether the other person of the open chat is typing (from the poll).
  final ValueNotifier<bool> _partnerTyping = ValueNotifier(false);

  // Tabs that load their own list from the server when opened: the feed
  // tabs "Đang theo dõi" (`following`) and "Đa phương tiện" (`media`), and the
  // notification filters (`interactions`, `friends`). Keyed by the API name.
  final Map<String, _ServerTab> _feedTabs = {
    'following': _ServerTab(),
    'media': _ServerTab(),
  };
  final Map<String, _ServerTab> _notificationTabs = {
    'interactions': _ServerTab(),
    'friends': _ServerTab(),
  };

  // Unread notifications according to the server (null: count the loaded ones).
  int? _serverUnread;

  int get _unreadNotificationCount =>
      _serverUnread ??
      _notifications.where((notification) => !notification.isRead).length;

  @override
  void initState() {
    super.initState();
    if (widget.api.isRemote) VideoShare.handler = _shareVideoToChat;
    final seed = widget.api.seed;
    if (seed != null) {
      _apply(seed);
    } else {
      _loading = true;
      _load();
      _startPush();
      _startPresenceHeartbeat();
      _inboxTimer = Timer.periodic(
        _inboxPollEvery,
        (_) => _refreshConversations(),
      );
    }
  }

  /// Messages waiting in all conversations, for the badge on the Messages icon.
  int get _unreadMessageCount =>
      _conversations.fold(0, (sum, c) => sum + c.unreadCount);

  void _startPresenceHeartbeat() {
    _presenceTimer?.cancel();
    widget.api.sendPresence().ignore();
    _presenceTimer = Timer.periodic(_presenceHeartbeatEvery, (_) {
      if (mounted) {
        widget.api.sendPresence().ignore();
      }
    });
  }

  final List<StreamSubscription<Object?>> _pushSubscriptions = [];

  /// Registers this phone for pushes and reacts to them. Works without push
  /// (permission refused, no Firebase config): then `start()` returns null.
  Future<void> _startPush() async {
    final token = await widget.push.start();
    if (token == null || !mounted) return;

    final platform = defaultTargetPlatform == TargetPlatform.iOS
        ? 'ios'
        : 'android';
    Future<void> register(String value) async {
      try {
        await _guard(() => widget.api.registerDevice(value, platform));
      } on ApiException {
        // Push is a convenience; the next start tries again.
      }
    }

    await register(token);
    _pushSubscriptions
      ..add(widget.push.tokenRefreshed.listen(register))
      // The app is open: just refresh what the push is about.
      ..add(widget.push.foreground.listen((_) => _load(silent: true)))
      ..add(widget.push.opened.listen((m) => _openFromPush(m.data)));

    final launch = await widget.push.launchMessage();
    if (launch != null) _openFromPush(launch.data);
  }

  /// Opens what a tapped push is about.
  Future<void> _openFromPush(Map<String, String> data) async {
    // The lists may be older than the push, so load first.
    while (_loading && mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);

    final type = data['type'];
    if (type == 'message') {
      await _load(silent: true);
      final conversation = _conversations
          .where((c) => c.id == data['conversationId'])
          .firstOrNull;
      if (conversation != null && mounted) {
        await _openConversation(conversation);
      }
    } else if (data['postId'] != null) {
      _openPost(data['postId']!);
    } else {
      _load(silent: true);
      setState(() => _selectedIndex = AppTab.friends.index);
    }
  }

  @override
  void dispose() {
    if (VideoShare.handler == _shareVideoToChat) VideoShare.handler = null;
    for (final subscription in _pushSubscriptions) {
      subscription.cancel();
    }
    _presenceTimer?.cancel();
    _videoTimer?.cancel();
    _inboxTimer?.cancel();
    _chatTimer?.cancel();
    _chatChanges.dispose();
    _partnerTyping.dispose();
    super.dispose();
  }

  void _apply(AppSnapshot snapshot) {
    _serverUnread = snapshot.unreadNotificationCount;
    _posts = List<Post>.from(snapshot.posts);
    _feedPostIds = snapshot.feedPostIds == null
        ? null
        : Set<String>.from(snapshot.feedPostIds!);
    _savedPostIds
      ..clear()
      ..addAll(snapshot.savedPostIds);
    _hiddenPostIds
      ..clear()
      ..addAll(snapshot.hiddenPostIds);
    _stories = List<Story>.from(snapshot.stories);
    _users = List<UserModel>.from(snapshot.users);
    _pendingFriendIds = Set<String>.from(snapshot.pendingFriendIds);
    // A full reload has no message bodies; keep the ones already loaded so an
    // open chat does not flash its "no messages" text.
    final loadedMessages = {for (final c in _conversations) c.id: c.messages};
    _conversations
      ..clear()
      ..addAll([
        for (final c in snapshot.conversations)
          (c.messages.isEmpty && (loadedMessages[c.id]?.isNotEmpty ?? false))
              ? _copyConversation(c, messages: loadedMessages[c.id])
              : c,
      ]);
    _notifications = List<SocialNotification>.from(snapshot.notifications);
    _friendRequests = List<FriendRequest>.from(snapshot.friendRequests);
    _feedCursor = snapshot.feedCursor;
    _exploreCursor = snapshot.exploreCursor;
    _notificationsCursor = snapshot.notificationsCursor;
    _usersCursor = snapshot.usersCursor;
    _loadGeneration++;
  }

  /// Runs one "next page" load at a time per list; errors are only shown, and
  /// the next scroll near the end tries again.
  Future<void> _loadMore(
    String list,
    String? cursor,
    Future<void> Function(String cursor, int generation) run,
  ) async {
    if (cursor == null) return;
    // After a failure wait a little, or every scroll event near the end would
    // ask again.
    final failedAt = _loadMoreFailedAt[list];
    if (failedAt != null &&
        DateTime.now().difference(failedAt) < loadMoreRetryDelay) {
      return;
    }
    if (!_loadingMore.add(list)) return;
    try {
      await _guard(() => run(cursor, _loadGeneration));
      _loadMoreFailedAt.remove(list);
    } on ApiException catch (error) {
      _loadMoreFailedAt[list] = DateTime.now();
      if (!mounted || error.isUnauthenticated) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.displayMessage)));
    } finally {
      _loadingMore.remove(list);
    }
  }

  /// Adds posts the app does not have yet, newest first.
  void _addPosts(PostPage page) {
    final known = {for (final post in _posts) post.id};
    _posts = [
      ..._posts,
      for (final post in page.posts)
        if (!known.contains(post.id)) post,
    ]..sort((a, b) => b.id.compareTo(a.id));
    _savedPostIds.addAll(page.savedPostIds);
    _hiddenPostIds.addAll(page.hiddenPostIds);
  }

  Future<void> _loadMoreFeed() =>
      _loadMore('feed', _feedCursor, (cursor, generation) async {
        final page = await widget.api.loadMoreFeed(cursor);
        if (!mounted || generation != _loadGeneration) return;
        setState(() {
          _addPosts(page);
          _feedPostIds = {...?_feedPostIds, for (final p in page.posts) p.id};
          _feedCursor = page.nextCursor;
        });
      });

  /// Loads a feed tab (`following`, `media`) from the server: the first page
  /// when the tab is opened or refreshed, the next one when scrolling to the
  /// end. The posts join [_posts] like any other, so likes and comments stay
  /// in step; the tab only keeps which ids belong to it.
  Future<void> _loadFeedTab(String filter, {bool more = false}) async {
    final tab = _feedTabs[filter]!;
    if (tab.loading) return;
    final cursor = more ? tab.cursor : null;
    if (more && cursor == null) return;
    setState(() {
      tab.loading = true;
      tab.error = null;
    });
    try {
      final page = await _guard(
        () => widget.api.loadFeedFilter(filter, cursor: cursor),
      );
      if (!mounted) return;
      final ids = {for (final post in page.posts) post.id};
      setState(() {
        _addPosts(page);
        // Every tab is part of the feed, so Home lists these posts too.
        _feedPostIds = {...?_feedPostIds, ...ids};
        tab
          ..ids = more ? {...?tab.ids, ...ids} : ids
          ..cursor = page.nextCursor
          ..loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        tab.loading = false;
        if (!error.isUnauthenticated) tab.error = error.displayMessage;
      });
    }
  }

  /// Same for a notification filter (`interactions`, `friends`).
  Future<void> _loadNotificationTab(
    String category, {
    bool more = false,
  }) async {
    final tab = _notificationTabs[category]!;
    if (tab.loading) return;
    final cursor = more ? tab.cursor : null;
    if (more && cursor == null) return;
    setState(() {
      tab.loading = true;
      tab.error = null;
    });
    try {
      final page = await _guard(
        () => widget.api.loadNotificationCategory(category, cursor: cursor),
      );
      if (!mounted) return;
      final ids = {for (final n in page.notifications) n.id};
      setState(() {
        final known = {for (final n in _notifications) n.id};
        _notifications = [
          ..._notifications,
          for (final n in page.notifications)
            if (!known.contains(n.id)) n,
        ];
        tab
          ..ids = more ? {...?tab.ids, ...ids} : ids
          ..cursor = page.nextCursor
          ..loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        tab.loading = false;
        if (!error.isUnauthenticated) tab.error = error.displayMessage;
      });
    }
  }

  /// Server search for the Messages screen. Conversations the app had not
  /// loaded yet are added to [_conversations] so they can be opened.
  Future<List<Conversation>> _searchConversations(String query) async {
    final found = await _guard(() => widget.api.searchConversations(query));
    if (!mounted) return const [];
    final result = <Conversation>[];
    for (final conversation in found) {
      var known = _findConversation(conversation.id);
      if (known == null) {
        _conversations.add(conversation);
        known = conversation;
      }
      result.add(known);
    }
    if (result.any((c) => c.messages.isEmpty)) _chatChanges.value++;
    return result;
  }

  /// Opens the stories of one person (from their profile), or mine.
  Future<void> _openStoriesOf(UserModel user) async {
    List<Story> stories;
    if (user.id == _currentUser.id) {
      stories = _stories.where((s) => s.user.id == user.id).toList();
    } else {
      try {
        stories = await _guard(() => widget.api.loadUserStories(user.id));
      } on ApiException catch (error) {
        if (!mounted || error.isUnauthenticated) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.displayMessage)));
        return;
      }
    }
    if (!mounted) return;
    if (stories.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Không có tin để xem')));
      return;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => StoryViewerScreen(
          stories: stories,
          initialIndex: 0,
          onViewed: _handleStoryViewed,
          currentUserId: _currentUser.id,
          onDelete: _handleDeleteStory,
          onChangePrivacy: _handleStoryPrivacy,
          onReact: widget.api.isRemote ? _reactToStory : null,
          onReply: widget.api.isRemote ? _replyToStory : null,
          audio: widget.audio,
        ),
      ),
    );
  }

  /// "Gửi cho bạn bè" on a YouTube video: pick conversations and send the
  /// video as a card.
  void _shareVideoToChat(BuildContext context, YoutubeVideo video) {
    showVideoSharePicker(
      context,
      video: video,
      conversations: _conversations,
      onSend: _handleSendMessage,
    );
  }

  /// Sends [text] to [friend] without opening the chat, starting the
  /// conversation first when there is none, and says so with [confirmation].
  Future<void> _sendQuickMessage(
    UserModel friend,
    String text,
    String confirmation,
  ) async {
    Conversation? conversation = _conversations
        .where((c) => c.user.id == friend.id)
        .firstOrNull;
    if (conversation == null) {
      final Conversation started;
      try {
        started = await _guard(() => widget.api.startConversation(friend));
      } on ApiException catch (error) {
        if (!mounted || error.isUnauthenticated) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.displayMessage)));
        return;
      }
      if (!mounted) return;
      if (!_conversations.any((c) => c.id == started.id)) {
        _conversations.insert(0, started);
      }
      setState(() {});
      _chatChanges.value++;
      conversation = started;
    }

    _handleSendMessage(conversation.id, text);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(confirmation),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  void _reactToNote(UserModel author, String emoji) => _sendQuickMessage(
    author,
    'Đã bày tỏ cảm xúc $emoji với ghi chú của bạn',
    'Đã gửi cảm xúc $emoji',
  );

  void _reactToStory(Story story, String emoji) => _sendQuickMessage(
    story.user,
    'Đã phản hồi tin của bạn: $emoji',
    'Đã phản hồi tin với $emoji',
  );

  // Same texts as the web (stories/page.tsx, ViewNoteModal.tsx), so both
  // people read the same message whichever app answered.
  void _replyToStory(Story story, String text) => _sendQuickMessage(
    story.user,
    'Đã phản hồi tin của bạn: $text',
    'Đã gửi phản hồi tin',
  );

  void _replyToNote(UserModel author, String text) => _sendQuickMessage(
    author,
    'Đã phản hồi ghi chú của bạn: $text',
    'Đã gửi phản hồi ghi chú',
  );

  /// Changes who can see one of my stories; undone with a message if refused.
  void _handleStoryPrivacy(Story story, String privacy) {
    final value = privacyValue(privacy);
    if (value == null) return;
    final before = _stories;
    setState(() {
      _stories = [
        for (final s in _stories)
          s.id == story.id ? s.copyWith(privacy: privacy) : s,
      ];
    });
    _sync(
      () => widget.api.updateStoryPrivacy(story.id, value),
      rollback: () => _stories = before,
    );
  }

  /// Deletes one of my stories; it disappears at once and comes back with a
  /// message if the server refuses.
  void _handleDeleteStory(Story story) {
    final before = _stories;
    setState(() => _stories = _stories.where((s) => s.id != story.id).toList());
    _sync(
      () => widget.api.deleteStory(story.id),
      rollback: () => _stories = before,
    );
  }

  Map<String, ServerTabState> _tabStates(Map<String, _ServerTab> tabs) => {
    for (final entry in tabs.entries)
      entry.key: ServerTabState(
        ids: entry.value.ids,
        loading: entry.value.loading,
        error: entry.value.error,
      ),
  };

  Future<void> _loadMoreExplore() =>
      _loadMore('explore', _exploreCursor, (cursor, generation) async {
        final page = await widget.api.loadMoreExplore(cursor);
        if (!mounted || generation != _loadGeneration) return;
        setState(() {
          _addPosts(page);
          _exploreCursor = page.nextCursor;
        });
      });

  Future<void> _loadMoreNotifications() => _loadMore(
    'notifications',
    _notificationsCursor,
    (cursor, generation) async {
      final page = await widget.api.loadMoreNotifications(cursor);
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        final known = {for (final n in _notifications) n.id};
        _notifications = [
          ..._notifications,
          for (final n in page.notifications)
            if (!known.contains(n.id)) n,
        ];
        _notificationsCursor = page.nextCursor;
      });
    },
  );

  Future<void> _loadMoreUsers() =>
      _loadMore('users', _usersCursor, (cursor, generation) async {
        final page = await widget.api.searchUsers(cursor: cursor);
        if (!mounted || generation != _loadGeneration) return;
        setState(() {
          final known = {for (final user in _users) user.id};
          _users = [
            ..._users,
            for (final user in page.users)
              if (!known.contains(user.id)) user,
          ];
          _pendingFriendIds = {..._pendingFriendIds, ...page.pendingIds};
          _usersCursor = page.nextCursor;
        });
      });

  /// Pull-to-refresh: reload everything now, and say so if it fails.
  Future<void> _refreshAll() async {
    try {
      final snapshot = await _guard(() => widget.api.load(_currentUser));
      if (!mounted) return;
      setState(() {
        _apply(snapshot);
        _loadedAt = DateTime.now();
      });
      _chatChanges.value++;
    } on ApiException catch (error) {
      if (!mounted || error.isUnauthenticated) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.displayMessage)));
    }
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final snapshot = await widget.api.load(_currentUser);
      if (!mounted) return;
      setState(() {
        _apply(snapshot);
        _loading = false;
        _loadError = null;
        _loadedAt = DateTime.now();
      });
      _loadNotes();
    } on ApiException catch (error) {
      if (!mounted) return;
      if (error.isUnauthenticated) {
        widget.onLogout(notice: 'Phiên đăng nhập đã hết hạn');
        return;
      }
      // A failed background refresh keeps what is on screen.
      if (!silent) {
        setState(() {
          _loading = false;
          _loadError = error.displayMessage;
        });
      }
    }
  }

  /// Runs a server call for a change the screen already shows. If it fails,
  /// [rollback] undoes the change and a message explains why.
  Future<void> _sync(
    Future<void> Function() call, {
    VoidCallback? rollback,
  }) async {
    try {
      await call();
    } on ApiException catch (error) {
      if (!mounted) return;
      if (error.isUnauthenticated) {
        widget.onLogout(notice: 'Phiên đăng nhập đã hết hạn');
        return;
      }
      if (rollback != null) setState(rollback);
      // Replace a "done" message the screen already showed for this change.
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.displayMessage)));
    }
  }

  /// The server converts a new video on its queue, so ask every 5 s (for at
  /// most 5 minutes) until my video posts are ready or have failed.
  void _watchVideos() {
    _videoTimer?.cancel();
    var rounds = 0;
    bool waiting(Post post) =>
        post.author.id == _currentUser.id &&
        post.video != null &&
        post.video!.localPath == null &&
        post.video!.isProcessing;

    _videoTimer = Timer.periodic(const Duration(seconds: 5), (timer) async {
      final pending = _posts.where(waiting).toList();
      if (pending.isEmpty || ++rounds > 60) {
        timer.cancel();
        return;
      }
      for (final post in pending) {
        try {
          final fresh = await widget.api.loadPost(post.id);
          if (!mounted || fresh.video == null || fresh.video!.isProcessing) {
            continue;
          }
          setState(() {
            _posts = [for (final p in _posts) p.id == post.id ? fresh : p];
          });
        } on ApiException {
          // Try again on the next round.
        }
      }
    });
  }

  void _handleAddPhotosPost(
    String text,
    String feeling,
    String privacy,
    List<String> photoPaths,
  ) => _handleAddPost(
    text,
    feeling,
    privacy,
    photoPaths.first,
    null,
    photoPaths: photoPaths,
  );

  void _handleAddVideoPost(
    String text,
    String feeling,
    String privacy,
    String videoPath,
  ) => _handleAddPost(text, feeling, privacy, null, null, videoPath: videoPath);

  void _handleAddPost(
    String text,
    String feeling,
    String privacy,
    String? imageUrl,
    String? imageId, {
    String? videoPath,
    List<String> photoPaths = const [],
  }) {
    final draft = Post(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      author: _currentUser,
      content: text,
      imageUrl: imageUrl,
      imageUrls: photoPaths,
      imageId: imageId,
      feeling: feeling,
      privacy: privacy,
      createdAt: 'Vừa xong',
      likes: 0,
      comments: 0,
      shares: 0,
      isLiked: false,
      video: videoPath == null ? null : PostVideo.draft(videoPath),
    );
    setState(() {
      _posts.insert(0, draft);
      _feedPostIds?.add(draft.id);
      _selectedIndex = AppTab.home.index;
    });

    _sync(
      () async {
        final saved = await widget.api.createPost(draft);
        if (!mounted || saved.id == draft.id) return;
        setState(() {
          _posts = _posts
              .map((post) => post.id == draft.id ? saved : post)
              .toList();
          _feedPostIds
            ?..remove(draft.id)
            ..add(saved.id);
        });
        _watchVideos();
      },
      rollback: () {
        _posts = _posts.where((post) => post.id != draft.id).toList();
        _feedPostIds?.remove(draft.id);
      },
    );
  }

  void _setLiked(String postId, bool liked) {
    final post = _posts.firstWhere((post) => post.id == postId);
    if (post.isLiked == liked) return;
    _applyReaction(postId, liked ? 'like' : null);
  }

  /// My reaction on a post (null: none) with the counters that go with it.
  void _applyReaction(String postId, String? reaction) {
    _posts = _posts.map((post) {
      if (post.id != postId) return post;
      final counts = {...post.reactionCounts};
      final before = post.isLiked ? (post.reaction ?? 'like') : null;
      if (before != null) {
        final left = (counts[before] ?? 1) - 1;
        left <= 0 ? counts.remove(before) : counts[before] = left;
      }
      if (reaction != null) counts[reaction] = (counts[reaction] ?? 0) + 1;
      final change = (reaction != null ? 1 : 0) - (before != null ? 1 : 0);
      return post.copyWith(
        isLiked: reaction != null,
        likes: post.likes + change,
        reaction: reaction,
        clearReaction: reaction == null,
        reactionCounts: counts,
      );
    }).toList();
  }

  void _handleToggleLike(String postId) {
    final post = _posts.firstWhere((post) => post.id == postId);
    final liked = !post.isLiked;
    setState(() => _setLiked(postId, liked));
    _sync(
      () => widget.api.setLiked(postId, liked),
      rollback: () => _setLiked(postId, !liked),
    );
  }

  /// Chooses one of the six reactions; choosing the one already there removes it.
  void _handleReaction(String postId, String reaction) {
    final post = _posts.firstWhere((post) => post.id == postId);
    final before = post.isLiked ? (post.reaction ?? 'like') : null;
    if (before == reaction) {
      _handleToggleLike(postId);
      return;
    }
    setState(() => _applyReaction(postId, reaction));
    _sync(
      () => widget.api.setLiked(postId, true, reaction: reaction),
      rollback: () => _applyReaction(postId, before),
    );
  }

  void _setSaved(String postId, bool saved) {
    setState(() {
      saved ? _savedPostIds.add(postId) : _savedPostIds.remove(postId);
    });
    _sync(
      () => widget.api.setSaved(postId, saved),
      rollback: () {
        saved ? _savedPostIds.remove(postId) : _savedPostIds.add(postId);
      },
    );
  }

  void _handleToggleSave(String postId) =>
      _setSaved(postId, !_savedPostIds.contains(postId));

  void _openSavedPosts() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SavedPostsScreen(
          // A server knows every saved post; the mock app only knows the ones
          // saved in this session, newest first.
          load: widget.api.isRemote
              ? () => _guard(widget.api.loadSavedPosts)
              : () async => [
                  for (final id in _savedPostIds.toList().reversed)
                    ..._posts.where((post) => post.id == id),
                ],
          onUnsave: (postId) => _setSaved(postId, false),
          onOpenProfile: widget.api.isRemote ? _openProfile : null,
        ),
      ),
    );
  }

  void _handleHidePost(String postId) {
    setState(() => _hiddenPostIds.add(postId));
    _sync(
      () => widget.api.setHidden(postId, true),
      rollback: () => _hiddenPostIds.remove(postId),
    );
  }

  void _handleUnhidePost(String postId) {
    setState(() => _hiddenPostIds.remove(postId));
    _sync(
      () => widget.api.setHidden(postId, false),
      rollback: () => _hiddenPostIds.add(postId),
    );
  }

  void _handleAddStory(Story story) {
    setState(() {
      _stories = [story, ..._stories];
      _selectedIndex = AppTab.home.index;
    });

    _sync(
      () async {
        final saved = await widget.api.createStory(story);
        if (!mounted || saved.id == story.id) return;
        setState(() {
          _stories = _stories.map((s) => s.id == story.id ? saved : s).toList();
        });
      },
      rollback: () {
        _stories = _stories.where((s) => s.id != story.id).toList();
      },
    );
  }

  /// Runs a server call the caller handles errors for. A rejected sign-in
  /// still sends the user back to the login screen first.
  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on ApiException catch (error) {
      if (error.isUnauthenticated && mounted) {
        widget.onLogout(notice: 'Phiên đăng nhập đã hết hạn');
      }
      rethrow;
    }
  }

  void _replacePost(String postId, Post Function(Post) change) {
    _posts = _posts
        .map((post) => post.id == postId ? change(post) : post)
        .toList();
  }

  void _replaceUser(String userId, UserModel Function(UserModel) change) {
    _users = _users
        .map((user) => user.id == userId ? change(user) : user)
        .toList();
  }

  Future<void> _handleShare(String postId, String target) async {
    try {
      final shares = await _guard(() => widget.api.sharePost(postId, target));
      if (!mounted) return;
      setState(
        () => _replacePost(postId, (post) => post.copyWith(shares: shares)),
      );
    } on ApiException catch (error) {
      if (!mounted || error.isUnauthenticated) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.displayMessage)));
    }
  }

  late final PostInteractions _interactions = PostInteractions(
    currentUserId: widget.initialUser.id,
    loadComments: (postId) => _guard(() => widget.api.loadComments(postId)),
    addComment: (postId, text) =>
        _guard(() => widget.api.addComment(postId, text)),
    deleteComment: (postId, commentId) =>
        _guard(() => widget.api.deleteComment(commentId)),
    sharePost: _handleShare,
    onOpenProfile: _openProfile,
    report: _report,
    blockUser: _blockUser,
    changePrivacy: _changePrivacy,
  );

  void _openProfile(UserModel user) {
    if (user.id == _currentUser.id) {
      // Leave any open comment sheet or profile, then show our own tab.
      Navigator.of(context).popUntil((route) => route.isFirst);
      setState(() => _selectedIndex = AppTab.profile.index);
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => UserProfileScreen(
          user: user,
          onOpenProfile: _openProfile,
          onOpenStories: _openStoriesOf,
          audio: widget.audio,
          onLoadPhotos: (userId, cursor) =>
              _guard(() => widget.api.loadUserPhotos(userId, cursor: cursor)),
          onLoadFriends: (userId, cursor) =>
              _guard(() => widget.api.loadUserFriends(userId, cursor: cursor)),
          load: () => _guard(() => widget.api.loadProfile(user.id)),
          onSendRequest: (userId) => _guard(() async {
            await widget.api.sendFriendRequest(userId);
            if (mounted) {
              setState(
                () => _pendingFriendIds = {..._pendingFriendIds, userId},
              );
            }
          }),
          onAccept: (requestId) => _guard(() async {
            final friend = await widget.api.acceptFriendRequest(requestId);
            if (!mounted) return;
            setState(() {
              _friendRequests = _friendRequests
                  .where((request) => request.id != requestId)
                  .toList();
              // Accepting also makes the two follow each other (server rule).
              _replaceUser(
                friend.id,
                (user) => user.copyWith(isFriend: true, isFollowing: true),
              );
            });
            _load(silent: true); // the follower counts changed too
          }),
          onDeleteRequest: (requestId) => _guard(() async {
            await widget.api.deleteFriendRequest(requestId);
            if (!mounted) return;
            setState(() {
              _friendRequests = _friendRequests
                  .where((request) => request.id != requestId)
                  .toList();
              _pendingFriendIds = {..._pendingFriendIds}..remove(user.id);
            });
          }),
          onMessage: _startConversation,
          onReport: (reason, details) =>
              _report('user', user.id, reason, details),
          onBlock: _blockUser,
          onUnblock: _unblockUser,
          onFollow: widget.api.isRemote
              ? (userId) => _guard(() async {
                  await widget.api.followUser(userId);
                  if (mounted) {
                    setState(() {
                      _replaceUser(
                        userId,
                        (u) => u.copyWith(
                          isFollowing: true,
                          followersCount: u.followersCount + 1,
                        ),
                      );
                    });
                  }
                })
              : null,
          onUnfollow: widget.api.isRemote
              ? (userId) => _guard(() async {
                  await widget.api.unfollowUser(userId);
                  if (mounted) {
                    setState(() {
                      _replaceUser(
                        userId,
                        (u) => u.copyWith(
                          isFollowing: false,
                          followersCount: (u.followersCount - 1).clamp(
                            0,
                            999999,
                          ),
                        ),
                      );
                    });
                  }
                })
              : null,
          onLoadFollowers: widget.api.isRemote
              ? (userId, cursor) => _guard(
                  () => widget.api.loadFollowers(userId, cursor: cursor),
                )
              : null,
          onLoadFollowing: widget.api.isRemote
              ? (userId, cursor) => _guard(
                  () => widget.api.loadFollowing(userId, cursor: cursor),
                )
              : null,
          onUnfriend: (userId) => _guard(() async {
            await widget.api.unfriend(userId);
            if (mounted) {
              setState(
                () => _replaceUser(userId, (u) => u.copyWith(isFriend: false)),
              );
            }
          }),
        ),
      ),
    );
  }

  void _handleAcceptRequest(FriendRequest request) {
    final before = _friendRequests;
    setState(() {
      _friendRequests = before.where((r) => r.id != request.id).toList();
      // Accepting also makes the two follow each other (server rule).
      _replaceUser(
        request.sender.id,
        (user) => user.copyWith(isFriend: true, isFollowing: true),
      );
    });
    _sync(
      () async {
        await widget.api.acceptFriendRequest(request.id);
        if (mounted && widget.api.isRemote) {
          _load(silent: true); // the follower counts changed too
        }
      },
      rollback: () {
        _friendRequests = before;
        _replaceUser(
          request.sender.id,
          (user) => user.copyWith(isFriend: false, isFollowing: false),
        );
      },
    );
  }

  void _handleDeclineRequest(FriendRequest request) {
    final before = _friendRequests;
    setState(
      () => _friendRequests = before.where((r) => r.id != request.id).toList(),
    );
    _sync(
      () => widget.api.deleteFriendRequest(request.id),
      rollback: () => _friendRequests = before,
    );
  }

  void _handleDeletePost(String postId) {
    final index = _posts.indexWhere((post) => post.id == postId);
    if (index == -1) return;
    final removed = _posts[index];
    final wasInFeed = _feedPostIds?.contains(postId) ?? false;
    final wasSaved = _savedPostIds.contains(postId);
    final wasHidden = _hiddenPostIds.contains(postId);

    final removedNotifications = _notifications;
    setState(() {
      _posts = [..._posts]..removeAt(index);
      _feedPostIds?.remove(postId);
      _savedPostIds.remove(postId);
      _hiddenPostIds.remove(postId);
      // The server deletes them with the post.
      _notifications = _notifications.where((n) => n.postId != postId).toList();
    });

    _sync(
      () => widget.api.deletePost(postId),
      rollback: () {
        _notifications = removedNotifications;
        _posts = [..._posts]..insert(index.clamp(0, _posts.length), removed);
        if (wasInFeed) _feedPostIds?.add(postId);
        if (wasSaved) _savedPostIds.add(postId);
        if (wasHidden) _hiddenPostIds.add(postId);
      },
    );
  }

  /// Changes who can see one of our own posts (server only).
  Future<bool> _changePrivacy(String postId, String privacyLabel) async {
    final index = _posts.indexWhere((post) => post.id == postId);
    final value = privacyValue(privacyLabel);
    if (index == -1 || value == null) return false;
    final before = _posts[index];
    if (before.privacy == privacyLabel) return true;
    var done = true;

    setState(
      () => _replacePost(postId, (p) => p.copyWith(privacy: privacyLabel)),
    );
    await _sync(
      () => widget.api.updatePostPrivacy(postId, value),
      rollback: () {
        done = false;
        _replacePost(postId, (p) => p.copyWith(privacy: before.privacy));
      },
    );
    return done;
  }

  Future<void> _report(
    String targetType,
    String targetId,
    String reason,
    String? details,
  ) => _guard(
    () => widget.api.report(
      targetType: targetType,
      targetId: targetId,
      reason: reason,
      details: details,
    ),
  );

  /// Blocks [user] and removes them from everything on screen. Errors go to
  /// the caller, which shows them.
  Future<void> _blockUser(UserModel user) async {
    await _guard(() => widget.api.blockUser(user.id));
    if (!mounted) return;
    final id = user.id;
    setState(() {
      _posts = _posts.where((p) => p.author.id != id).toList();
      _stories = _stories.where((s) => s.user.id != id).toList();
      _users = _users.where((u) => u.id != id).toList();
      _conversations.removeWhere((c) => c.user.id == id);
      _notifications = _notifications.where((n) => n.actor.id != id).toList();
      _friendRequests = _friendRequests
          .where((r) => r.sender.id != id)
          .toList();
      _pendingFriendIds = {..._pendingFriendIds}..remove(id);
    });
    _chatChanges.value++;
    // Counts, saved posts and the like are easiest to get right from the server.
    _load(silent: true);
  }

  Future<void> _unblockUser(String userId) async {
    await _guard(() => widget.api.unblockUser(userId));
    if (!mounted) return;
    _load(silent: true);
  }

  void _openBlockedUsers() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BlockedUsersScreen(
          load: () => _guard(() => widget.api.loadBlockedUsers()),
          onUnblock: _unblockUser,
        ),
      ),
    );
  }

  void _handleStoryViewed(Story story) {
    if (!widget.api.isRemote ||
        story.user.id == _currentUser.id ||
        story.isViewed ||
        !_reportedStoryIds.add(story.id)) {
      return;
    }

    setState(() {
      _stories = _stories
          .map((s) => s.id == story.id ? s.copyWith(isViewed: true) : s)
          .toList();
    });
    // Seen marks are not worth an error message; the server just won't know.
    _guard(() => widget.api.markStoryViewed(story.id)).catchError((_) {});
  }

  /// Opens the post a notification is about.
  void _openPost(String postId) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PostDetailScreen(
          load: () => _guard(() => widget.api.loadPost(postId)),
          interactions: _interactions,
          onSetLiked: (id, liked) => _guard(() async {
            await widget.api.setLiked(id, liked);
            if (mounted) setState(() => _setLiked(id, liked));
          }),
          onDelete: (id) => _guard(() async {
            await widget.api.deletePost(id);
            if (!mounted) return;
            setState(() {
              _posts = _posts.where((post) => post.id != id).toList();
              _feedPostIds?.remove(id);
              _notifications = _notifications
                  .where((n) => n.postId != id)
                  .toList();
            });
          }),
        ),
      ),
    );
  }

  void _handleSendFriendRequest(String userId) {
    _sync(() async {
      await widget.api.sendFriendRequest(userId);
      _pendingFriendIds = {..._pendingFriendIds, userId};
    });
  }

  void _openCreateScreen() {
    setState(() {
      _selectedIndex = AppTab.createPost.index;
    });
  }

  /// Fetches the notes. They are a nicety, so a failure leaves the old ones.
  Future<void> _loadNotes() async {
    if (!widget.api.isRemote) return;
    try {
      final fresh = await widget.api.loadNotes();
      if (!mounted) return;
      _notes
        ..clear()
        ..addAll(fresh);
      _chatChanges.value++;
    } on ApiException {
      // The next refresh tries again.
    }
  }

  Future<List<MusicTrack>> _searchMusic(String query) =>
      _guard(() => widget.api.searchMusic(query));

  /// Shares my note; the error goes to the sheet that asked.
  Future<void> _handleSetNote(
    String text,
    MusicTrack? track,
    String privacy,
  ) async {
    final note = await _guard(
      () => widget.api.setNote(
        text,
        track: track,
        privacy: privacyValue(privacy),
      ),
    );
    if (!mounted) return;
    _notes
      ..removeWhere((n) => n.user.id == _currentUser.id)
      ..insert(0, note);
    _chatChanges.value++;
  }

  Future<void> _handleDeleteNote() async {
    await _guard(() => widget.api.deleteNote());
    if (!mounted) return;
    _notes.removeWhere((n) => n.user.id == _currentUser.id);
    _chatChanges.value++;
  }

  void _openMessages() {
    _messagesOpen = true;
    _loadNotes();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MessagesScreen(
          onReactToNote: widget.api.isRemote ? _reactToNote : null,
          onReplyToNote: widget.api.isRemote ? _replyToNote : null,
          onReactToMessage: widget.api.isRemote ? _reactToMessage : null,
          onRecallMessage: widget.api.isRemote ? _recallMessage : null,
          onHideMessage: widget.api.isRemote ? _hideMessage : null,
          onPinMessage: widget.api.isRemote ? _pinMessage : null,
          onChangeTheme: widget.api.isRemote ? _setTheme : null,
          onChangeQuickReaction: widget.api.isRemote ? _setQuickReaction : null,
          loadMedia: widget.api.isRemote ? _loadMedia : null,
          conversations: _conversations,
          notes: widget.api.isRemote ? _notes : null,
          onSetNote: widget.api.isRemote ? _handleSetNote : null,
          onDeleteNote: widget.api.isRemote ? _handleDeleteNote : null,
          onSearchMusic: widget.api.isRemote ? _searchMusic : null,
          audio: widget.audio,
          onOpenConversation: _openConversation,
          refresh: widget.api.isRemote ? _chatChanges : null,
          friends: widget.api.isRemote ? _friendsToMessage : null,
          onStartConversation: widget.api.isRemote ? _startConversation : null,
          onSearchConversations: widget.api.isRemote
              ? _searchConversations
              : null,
          currentUser: _currentUser,
          onSendMessage: _handleSendMessage,
          onPickAttachment: widget.api.isRemote ? _pickPhoto : null,
          onSelectDesktopConversation: (conversation) {
            final hadUnread = conversation.unreadCount > 0;
            _markConversationRead(conversation.id);
            if (hadUnread) {
              _sync(() => widget.api.markConversationRead(conversation.id));
            }
          },
        ),
      ),
    ).then((_) => _messagesOpen = false);
  }

  /// Re-reads the conversation list, keeping the messages already loaded.
  Future<void> _refreshConversations() async {
    if (_refreshingConversations || _loading || _loadedAt == null) return;
    _refreshingConversations = true;
    if (_messagesOpen) {
      _loadNotes(); // notes come and go every day
    }
    try {
      final unreadBefore = {
        for (final c in _conversations) c.id: c.unreadCount,
      };
      final fresh = await _guard(() => widget.api.loadConversations());
      if (!mounted) return;
      setState(() {
        final merged = [
          for (final conversation in fresh)
            Conversation(
              id: conversation.id,
              user: conversation.user,
              lastMessage: conversation.lastMessage,
              time: conversation.time,
              // What is open is being read right now.
              unreadCount: conversation.id == _openChatId
                  ? 0
                  : conversation.unreadCount,
              messages:
                  _findConversation(conversation.id)?.messages ?? const [],
              partnerDeliveredId: conversation.partnerDeliveredId,
              partnerReadId: conversation.partnerReadId,
              pinnedMessage: conversation.pinnedMessage,
              theme: _pendingThemes[conversation.id] ?? conversation.theme,
              quickReaction:
                  _pendingQuickReactions[conversation.id] ??
                  conversation.quickReaction,
            ),
        ];
        _conversations
          ..clear()
          ..addAll(merged);
        _chatChanges.value++;
      });
      _announceNewMessages(unreadBefore);
    } on ApiException {
      // The next poll tries again.
    } finally {
      _refreshingConversations = false;
    }
  }

  bool _refreshingConversations = false;

  /// Tells the user about a message that arrived since the last look, on
  /// whatever screen is open. This is not a notification of the Notifications
  /// tab; the badge on the Messages icon keeps counting until it is read.
  void _announceNewMessages(Map<String, int> unreadBefore) {
    for (final conversation in _conversations) {
      final before = unreadBefore[conversation.id] ?? 0;
      if (conversation.unreadCount <= before ||
          conversation.id == _openChatId) {
        continue;
      }
      final preview = conversation.lastMessage.isEmpty
          ? 'đã gửi cho bạn một tin nhắn'
          : formatMessagePreview(conversation.lastMessage);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('${conversation.user.name}: $preview'),
            action: SnackBarAction(
              label: 'Xem',
              onPressed: () => _openConversation(conversation),
            ),
          ),
        );
      return; // one banner at a time; the badge has the full count
    }
  }

  /// Asks for messages newer than the last one we have, in the open chat.
  Future<void> _pollOpenChat() async {
    final id = _openChatId;
    if (id == null || _sendsInFlight > 0 || _pollingChat) return;
    final conversation = _findConversation(id);
    if (conversation == null) return;

    // Messages we just sent have a local id until the server answers.
    String? after;
    for (final message in conversation.messages.reversed) {
      if (!message.id.startsWith('message_')) {
        after = message.id;
        break;
      }
    }

    _pollingChat = true;
    try {
      final poll = await _guard(
        () => widget.api.loadNewMessages(id, afterMessageId: after),
      );
      if (!mounted || _openChatId != id || _sendsInFlight > 0) return;
      _partnerTyping.value = poll.otherTyping;
      final incoming = poll.messages;

      _applyMessageStates(id, poll.states);
      if (poll.hasChatMeta) {
        _updateConversation(
          id,
          (current) => _copyConversation(
            current,
            partnerDeliveredId: poll.partnerDeliveredId,
            partnerReadId: poll.partnerReadId,
            pinnedMessage: poll.pinnedMessage,
            clearPinnedMessage: poll.pinnedMessage == null,
            theme: _pendingThemes.containsKey(id) ? null : poll.theme,
            quickReaction: _pendingQuickReactions.containsKey(id)
                ? null
                : poll.quickReaction,
          ),
        );
      }

      final known = _findConversation(id)!.messages.map((m) => m.id).toSet();
      final fresh = incoming.where((m) => !known.contains(m.id)).toList();
      if (fresh.isEmpty) return;

      _updateConversation(id, (current) {
        return _copyConversation(
          current,
          messages: [...current.messages, ...fresh],
          lastMessage: fresh.last.text,
          time: fresh.last.time,
          unreadCount: 0,
        );
      });
      if (fresh.any((m) => m.senderId != _currentUser.id)) {
        _guard(() => widget.api.markConversationRead(id)).catchError((_) {});
      }
    } on ApiException {
      // The next poll tries again.
    } finally {
      _pollingChat = false;
    }
  }

  void _openNotifications() {
    final hadUnread = _unreadNotificationCount > 0;
    setState(() {
      _serverUnread = _serverUnread == null ? null : 0;
      _notifications = _notifications
          .map((notification) => _copyNotification(notification, isRead: true))
          .toList();
      _selectedIndex = AppTab.notifications.index;
    });
    if (hadUnread) _sync(widget.api.markAllNotificationsRead);
  }

  void _handleNotificationTap(SocialNotification notification) {
    setState(() {
      _notifications = _notifications
          .map(
            (current) => current.id == notification.id
                ? _copyNotification(current, isRead: true)
                : current,
          )
          .toList();
    });

    if (widget.api.isRemote) {
      // Friend notifications open the person (where a request can be
      // answered); the rest open the post they are about.
      if (notification.type == 'friend') {
        _openProfile(notification.actor);
      } else if (notification.postId != null) {
        _openPost(notification.postId!);
      }
      return;
    }

    if (notification.type == 'friend') {
      setState(() => _selectedIndex = AppTab.friends.index);
    } else if (notification.type == 'message') {
      _openMessages();
    } else {
      setState(() => _selectedIndex = AppTab.home.index);
    }
  }

  SocialNotification _copyNotification(
    SocialNotification notification, {
    required bool isRead,
  }) {
    return SocialNotification(
      id: notification.id,
      actor: notification.actor,
      description: notification.description,
      time: notification.time,
      type: notification.type,
      icon: notification.icon,
      iconColor: notification.iconColor,
      isRead: isRead,
      relatedContent: notification.relatedContent,
      postId: notification.postId,
    );
  }

  List<UserModel> _friendsToMessage() => [
    for (final user in _users)
      if (user.isFriend && user.id != _currentUser.id) user,
  ];

  /// Opens the chat with [friend], creating the conversation the first time.
  Future<void> _startConversation(UserModel friend) async {
    final existing = _conversations
        .where((c) => c.user.id == friend.id)
        .firstOrNull;
    if (existing != null) {
      await _openConversation(existing);
      return;
    }

    final Conversation started;
    try {
      started = await _guard(() => widget.api.startConversation(friend));
    } on ApiException catch (error) {
      if (!mounted || error.isUnauthenticated) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.displayMessage)));
      return;
    }
    if (!mounted) return;
    // The server may know a conversation this list has not loaded yet.
    if (!_conversations.any((c) => c.id == started.id)) {
      _conversations.insert(0, started);
    }
    setState(() {});
    _chatChanges.value++;
    await _openConversation(started);
  }

  Future<void> _openConversation(Conversation conversation) async {
    final hadUnread = conversation.unreadCount > 0;
    _markConversationRead(conversation.id);
    if (hadUnread) {
      _sync(() => widget.api.markConversationRead(conversation.id));
    }

    // The server list has no message bodies; fetch them before the chat opens.
    // (The mock answers null, so nothing waits there.)
    if (widget.api.isRemote) {
      await _sync(() async {
        final messages = await widget.api.loadMessages(conversation.id);
        if (messages == null) return;
        _updateConversation(
          conversation.id,
          (current) => _copyConversation(current, messages: messages),
        );
      });
      if (!mounted) return;
    }

    if (widget.api.isRemote) {
      _openChatId = conversation.id;
      _chatTimer?.cancel();
      _chatTimer = Timer.periodic(_chatPollEvery, (_) => _pollOpenChat());
    }

    try {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => ValueListenableBuilder<bool>(
            valueListenable: _partnerTyping,
            builder: (context, partnerTyping, _) => ChatScreen(
              isPartnerTyping: partnerTyping,
              conversations: _conversations,
              conversationId: conversation.id,
              currentUser: _currentUser,
              onSendMessage: (text, {attachmentPaths}) => _handleSendMessage(
                conversation.id,
                text,
                attachmentPaths: attachmentPaths,
              ),
              onPickAttachment: widget.api.isRemote ? _pickPhoto : null,
              onReactToMessage: widget.api.isRemote
                  ? (messageId, emoji) =>
                        _reactToMessage(conversation.id, messageId, emoji)
                  : null,
              onRecallMessage: widget.api.isRemote
                  ? (messageId) => _recallMessage(conversation.id, messageId)
                  : null,
              onHideMessage: widget.api.isRemote
                  ? (messageId) => _hideMessage(conversation.id, messageId)
                  : null,
              onPinMessage: widget.api.isRemote
                  ? (messageId) => _pinMessage(conversation.id, messageId)
                  : null,
              onUnpinMessage: widget.api.isRemote
                  ? () => _pinMessage(conversation.id, null)
                  : null,
              onChangeTheme: widget.api.isRemote
                  ? (theme) => _setTheme(conversation.id, theme)
                  : null,
              onChangeQuickReaction: widget.api.isRemote
                  ? (emoji) => _setQuickReaction(conversation.id, emoji)
                  : null,
              loadMedia: widget.api.isRemote
                  ? ({required images, cursor}) => _loadMedia(
                      conversation.id,
                      images: images,
                      cursor: cursor,
                    )
                  : null,
              onSendMessageTo: widget.api.isRemote
                  ? (conversationId, text) =>
                        _handleSendMessage(conversationId, text)
                  : null,
              onTyping: widget.api.isRemote
                  ? (typing) {
                      if (typing) {
                        widget.api.sendTyping(conversation.id).ignore();
                      } else {
                        widget.api.stopTyping(conversation.id).ignore();
                      }
                    }
                  : null,
              refresh: widget.api.isRemote ? _chatChanges : null,
            ),
          ),
        ),
      );
    } finally {
      _chatTimer?.cancel();
      _chatTimer = null;
      _openChatId = null;
      _partnerTyping.value = false;
    }
  }

  /// Follows what the server says changed on known messages (reactions, recalls).
  void _applyMessageStates(
    String conversationId,
    Map<String, MessageState> states,
  ) {
    if (states.isEmpty) return;
    final conversation = _findConversation(conversationId);
    if (conversation == null) return;
    var changed = false;
    final updated = [
      for (final message in conversation.messages)
        if (states[message.id] case final state? when _differs(message, state))
          message.withState(state)
        else
          message,
    ];
    for (var i = 0; i < updated.length; i++) {
      if (!identical(updated[i], conversation.messages[i])) changed = true;
    }
    if (changed) {
      _updateConversation(
        conversationId,
        (current) => _copyConversation(current, messages: updated),
      );
    }
  }

  bool _differs(ChatMessage message, MessageState state) =>
      message.isRecalled != state.isRecalled ||
      message.myReaction != state.myReaction ||
      message.reactions.toString() != state.reactions.toString();

  void _replaceMessage(String conversationId, ChatMessage replacement) {
    _updateConversation(
      conversationId,
      (current) => _copyConversation(
        current,
        messages: [
          for (final m in current.messages)
            m.id == replacement.id ? replacement : m,
        ],
      ),
    );
  }

  /// My reaction on a message (null takes it back), shown at once and undone
  /// if the server refuses.
  Future<void> _reactToMessage(
    String conversationId,
    String messageId,
    String? emoji,
  ) async {
    final conversation = _findConversation(conversationId);
    final before = conversation?.messages
        .where((m) => m.id == messageId)
        .firstOrNull;
    if (before == null || before.isRecalled) return;

    final counts = {...before.reactions};
    final old = before.myReaction;
    if (old != null) {
      final left = (counts[old] ?? 1) - 1;
      left <= 0 ? counts.remove(old) : counts[old] = left;
    }
    if (emoji != null) counts[emoji] = (counts[emoji] ?? 0) + 1;
    _replaceMessage(
      conversationId,
      before.withState(MessageState(reactions: counts, myReaction: emoji)),
    );

    try {
      final saved = await _guard(
        () => widget.api.reactToMessage(conversationId, messageId, emoji),
      );
      if (saved != null && mounted) _replaceMessage(conversationId, saved);
    } on ApiException catch (error) {
      if (!mounted) return;
      _replaceMessage(conversationId, before);
      if (!error.isUnauthenticated) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.displayMessage)));
      }
    }
  }

  /// Pins a message for both people (or removes the pin when [messageId] is null).
  /// Themes I chose that the server has not confirmed yet, so a poll that was
  /// already on its way cannot put the old colour back.
  final Map<String, String> _pendingThemes = {};

  Future<void> _setTheme(String conversationId, String theme) async {
    final previous = _findConversation(conversationId)?.theme;
    _pendingThemes[conversationId] = theme;
    _updateConversation(
      conversationId,
      (current) => _copyConversation(current, theme: theme),
    );
    try {
      await _guard(
        () => widget.api.setConversationTheme(conversationId, theme),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      _updateConversation(
        conversationId,
        (current) => _copyConversation(current, theme: previous ?? 'blue'),
      );
      if (error.isUnauthenticated) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.displayMessage)));
    } finally {
      _pendingThemes.remove(conversationId);
    }
  }

  final Map<String, String> _pendingQuickReactions = {};

  /// Same as the theme: shown at once, undone if the server refuses.
  Future<void> _setQuickReaction(String conversationId, String emoji) async {
    final previous = _findConversation(conversationId)?.quickReaction;
    _pendingQuickReactions[conversationId] = emoji;
    _updateConversation(
      conversationId,
      (current) => _copyConversation(current, quickReaction: emoji),
    );
    try {
      await _guard(() => widget.api.setQuickReaction(conversationId, emoji));
    } on ApiException catch (error) {
      if (!mounted) return;
      _updateConversation(
        conversationId,
        (current) => _copyConversation(
          current,
          quickReaction: previous ?? kDefaultQuickReaction,
        ),
      );
      if (error.isUnauthenticated) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.displayMessage)));
    } finally {
      _pendingQuickReactions.remove(conversationId);
    }
  }

  Future<MediaPage> _loadMedia(
    String conversationId, {
    required bool images,
    String? cursor,
  }) => _guard(
    () => widget.api.loadConversationMedia(
      conversationId,
      images: images,
      cursor: cursor,
    ),
  );

  Future<void> _pinMessage(String conversationId, String? messageId) async {
    try {
      final pinned = messageId == null
          ? null
          : await _guard(
              () => widget.api.pinMessage(conversationId, messageId),
            );
      if (messageId == null) {
        await _guard(() => widget.api.unpinMessage(conversationId));
      }
      if (!mounted) return;
      _updateConversation(
        conversationId,
        (current) => _copyConversation(
          current,
          pinnedMessage: pinned,
          clearPinnedMessage: pinned == null,
        ),
      );
    } on ApiException catch (error) {
      if (!mounted || error.isUnauthenticated) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.displayMessage)));
    }
  }

  Future<void> _recallMessage(String conversationId, String messageId) async {
    try {
      final saved = await _guard(
        () => widget.api.recallMessage(conversationId, messageId),
      );
      if (saved != null && mounted) {
        _replaceMessage(conversationId, saved);
        _refreshConversations();
      }
    } on ApiException catch (error) {
      if (!mounted || error.isUnauthenticated) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.displayMessage)));
    }
  }

  Future<void> _hideMessage(String conversationId, String messageId) async {
    try {
      await _guard(() => widget.api.hideMessage(conversationId, messageId));
      if (!mounted) return;
      _updateConversation(
        conversationId,
        (current) => _copyConversation(
          current,
          messages: [
            for (final m in current.messages)
              if (m.id != messageId) m,
          ],
        ),
      );
    } on ApiException catch (error) {
      if (!mounted || error.isUnauthenticated) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.displayMessage)));
    }
  }

  void _handleSendMessage(
    String conversationId,
    String text, {
    List<String>? attachmentPaths,
  }) {
    final attachments = [
      if (attachmentPaths != null)
        for (final p in attachmentPaths)
          ChatAttachment(
            id: 'temp_${DateTime.now().millisecondsSinceEpoch}_${p.hashCode}',
            type:
                p.endsWith('.jpg') || p.endsWith('.png') || p.endsWith('.jpeg')
                ? 'image'
                : 'file',
            url: p,
            name: p.split('/').last,
            mimeType: p.endsWith('.png')
                ? 'image/png'
                : (p.endsWith('.pdf') ? 'application/pdf' : 'image/jpeg'),
            sizeBytes: 1024,
          ),
    ];

    final message = ChatMessage(
      id: 'message_${DateTime.now().millisecondsSinceEpoch}',
      senderId: _currentUser.id,
      text: text,
      time: 'Vừa xong',
      attachments: attachments,
    );

    _updateConversation(conversationId, (conversation) {
      return _copyConversation(
        conversation,
        messages: [...conversation.messages, message],
        lastMessage: message.text.isNotEmpty
            ? message.text
            : (attachments.isNotEmpty ? '[Đính kèm]' : ''),
        time: message.time,
        unreadCount: 0,
      );
    });

    _sendsInFlight++;
    _sync(
      () async {
        final saved = await widget.api.sendMessage(
          conversationId,
          message,
          attachmentPaths: attachmentPaths,
        );
        if (!mounted || saved.id == message.id) return;
        _updateConversation(conversationId, (conversation) {
          return _copyConversation(
            conversation,
            messages: [
              for (final m in conversation.messages)
                m.id == message.id ? saved : m,
            ],
          );
        });
      },
      rollback: () {
        // _conversations is updated in place, so edit the list directly.
        final index = _conversations.indexWhere((c) => c.id == conversationId);
        if (index == -1) return;
        final conversation = _conversations[index];
        final remaining = conversation.messages
            .where((m) => m.id != message.id)
            .toList();
        _conversations[index] = _copyConversation(
          conversation,
          messages: remaining,
          lastMessage: remaining.isEmpty ? '' : remaining.last.text,
          time: remaining.isEmpty ? '' : remaining.last.time,
        );
      },
    ).whenComplete(() => _sendsInFlight--);
  }

  void _markConversationRead(String conversationId) {
    final conversation = _findConversation(conversationId);
    if (conversation == null || conversation.unreadCount == 0) return;

    _updateConversation(
      conversationId,
      (current) => _copyConversation(current, unreadCount: 0),
    );
  }

  Conversation? _findConversation(String conversationId) {
    for (final conversation in _conversations) {
      if (conversation.id == conversationId) return conversation;
    }
    return null;
  }

  void _updateConversation(
    String conversationId,
    Conversation Function(Conversation) update,
  ) {
    final conversationIndex = _conversations.indexWhere(
      (conversation) => conversation.id == conversationId,
    );
    if (conversationIndex == -1) return;

    _conversations[conversationIndex] = update(
      _conversations[conversationIndex],
    );
    setState(() {});
    _chatChanges.value++;
  }

  Conversation _copyConversation(
    Conversation conversation, {
    List<ChatMessage>? messages,
    String? lastMessage,
    String? time,
    int? unreadCount,
    String? partnerDeliveredId,
    String? partnerReadId,
    ChatMessage? pinnedMessage,
    bool clearPinnedMessage = false,
    String? theme,
    String? quickReaction,
  }) {
    return Conversation(
      id: conversation.id,
      user: conversation.user,
      lastMessage: lastMessage ?? conversation.lastMessage,
      time: time ?? conversation.time,
      unreadCount: unreadCount ?? conversation.unreadCount,
      messages: messages ?? conversation.messages,
      partnerDeliveredId: partnerDeliveredId ?? conversation.partnerDeliveredId,
      partnerReadId: partnerReadId ?? conversation.partnerReadId,
      pinnedMessage: clearPinnedMessage
          ? null
          : (pinnedMessage ?? conversation.pinnedMessage),
      theme: theme ?? conversation.theme,
      quickReaction: quickReaction ?? conversation.quickReaction,
    );
  }

  /// Opens the photo library. A refused permission or a missing library shows
  /// a message instead of crashing.
  Future<String?> _pickVideo() async {
    try {
      final picked = await widget.pickVideo();
      if (picked == null) return null;
      return await widget.compressVideo(picked);
    } on VideoRejected catch (error) {
      if (!mounted) return null;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
      return null;
    } on PlatformException {
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Không thể mở thư viện video. Hãy kiểm tra quyền truy cập.',
          ),
        ),
      );
      return null;
    }
  }

  Future<String?> _pickPhoto() async {
    try {
      return await widget.pickPhoto();
    } on PlatformException {
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Không thể mở thư viện ảnh. Hãy kiểm tra quyền truy cập.',
          ),
        ),
      );
      return null;
    }
  }

  /// Picks a photo, uploads it and returns the new avatar URL, for the Edit
  /// Profile screen.
  Future<String?> _changeAvatar() async {
    final path = await _pickPhoto();
    if (path == null) return null;

    String? url;
    await _sync(() async {
      url = (await widget.api.uploadAvatar(path)).avatarUrl;
    });
    return url;
  }

  /// Picks a photo and uploads it as the profile cover (Profile tab).
  Future<void> _changeCover() async {
    final path = await _pickPhoto();
    if (path == null) return;
    await _sync(() async {
      final saved = await widget.api.uploadCover(path);
      if (!mounted) return;
      setState(
        () => _applyUser(_currentUser.copyWith(coverUrl: saved.coverUrl)),
      );
    });
  }

  /// Deletes the account, then leaves every pushed screen and shows sign-in.
  /// A refused password throws to the dialog that asked.
  Future<void> _deleteAccount(String password) async {
    try {
      await widget.api.deleteAccount(password);
    } on ApiException catch (error) {
      if (error.isUnauthenticated) {
        widget.onLogout(notice: 'Phiên đăng nhập đã hết hạn');
        return;
      }
      rethrow;
    }
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    widget.onLogout(notice: 'Tài khoản đã được xóa');
  }

  Future<void> _openVerifyEmail() async {
    final verified = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => VerifyEmailScreen(api: widget.api)),
    );
    if (verified != true || !mounted) return;
    setState(() => _applyUser(_currentUser.copyWith(emailVerified: true)));
  }

  Future<void> _openEditProfile() async {
    final previousUser = _currentUser;
    final updatedUser = await Navigator.push<UserModel>(
      context,
      MaterialPageRoute(
        builder: (_) => EditProfileScreen(
          user: _currentUser,
          editAbout: widget.api.isRemote,
          onChangeAvatar: widget.api.isRemote ? _changeAvatar : null,
          onDeleteAccount: widget.api.isRemote ? _deleteAccount : null,
          onOpenBlocked: widget.api.isRemote ? _openBlockedUsers : null,
        ),
      ),
    );
    if (updatedUser == null) return;

    if (widget.api.isRemote &&
        updatedUser.showOnlineStatus != previousUser.showOnlineStatus) {
      widget.api.setShowOnlineStatus(updatedUser.showOnlineStatus).ignore();
    }

    setState(() => _applyUser(updatedUser));
    _sync(() async {
      final saved = await widget.api.updateProfile(updatedUser);
      if (!mounted || identical(saved, updatedUser)) return;
      setState(() => _applyUser(saved));
    }, rollback: () => _applyUser(previousUser));
  }

  /// Shows [user] as the current user everywhere their name or photo appears.
  void _applyUser(UserModel user) {
    _currentUser = user;
    _posts = _posts
        .map(
          (post) =>
              post.author.id == user.id ? post.copyWith(author: user) : post,
        )
        .toList();
    _stories = _stories
        .map(
          (story) =>
              story.user.id == user.id ? story.copyWith(user: user) : story,
        )
        .toList();
  }

  void _handleTabTap(int index) {
    // Opening Notifications also marks every notification as read.
    if (index == AppTab.notifications.index) {
      _openNotifications();
    } else {
      setState(() => _selectedIndex = index);
    }

    // With a server, other people's activity arrives only when we ask.
    final loadedAt = _loadedAt;
    if (widget.api.isRemote &&
        loadedAt != null &&
        DateTime.now().difference(loadedAt) > _refreshAfter) {
      _load(silent: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _loadError != null) {
      if (_loadError == null) {
        // The shape of the feed, so the app does not open on an empty page.
        return const Scaffold(
          body: SafeArea(child: SkeletonList(count: 3, posts: true)),
        );
      }
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_loadError!),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () {
                  setState(() {
                    _loading = true;
                    _loadError = null;
                  });
                  _load();
                },
                child: const Text('Thử lại'),
              ),
              TextButton(
                onPressed: widget.onLogout,
                child: const Text('Đăng xuất'),
              ),
            ],
          ),
        ),
      );
    }

    // Home shows the feed minus the posts hidden from it; Explore only the
    // public ones (with the mock data every post is on both).
    final feedPostIds = _feedPostIds;
    final homePosts = _posts
        .where(
          (post) =>
              !_hiddenPostIds.contains(post.id) &&
              (feedPostIds?.contains(post.id) ?? true),
        )
        .toList();
    final explorePosts = feedPostIds == null
        ? _posts
        : _posts.where((post) => post.privacy == 'Công khai').toList();

    // One screen per AppTab, in the same order.
    final screens = <Widget>[
      HomeScreen(
        unreadMessageCount: widget.api.isRemote ? _unreadMessageCount : 0,
        currentUser: _currentUser,
        posts: homePosts,
        stories: _stories,
        savedPostIds: _savedPostIds,
        onToggleLike: _handleToggleLike,
        onReact: widget.api.isRemote ? _handleReaction : null,
        onToggleSave: _handleToggleSave,
        onHidePost: _handleHidePost,
        onUndoHidePost: _handleUnhidePost,
        onOpenCreate: _openCreateScreen,
        onOpenStoryCreator: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => StoryCreatorScreen(
                currentUser: _currentUser,
                onStoryCreated: _handleAddStory,
                onPickPhoto: widget.api.isRemote ? _pickPhoto : null,
                onSearchMusic: widget.api.isRemote ? _searchMusic : null,
                audio: widget.audio,
                showPrivacy: widget.api.isRemote,
              ),
            ),
          );
        },
        onOpenMessages: _openMessages,
        isDarkMode: widget.isDarkMode,
        onToggleTheme: widget.onToggleTheme,
        interactions: widget.api.isRemote ? _interactions : null,
        onCommentCountChanged: (postId, count) => setState(
          () => _replacePost(postId, (post) => post.copyWith(comments: count)),
        ),
        onDeletePost: widget.api.isRemote ? _handleDeletePost : null,
        onStoryViewed: _handleStoryViewed,
        onRefresh: widget.api.isRemote ? _refreshAll : null,
        onLoadMore: widget.api.isRemote ? _loadMoreFeed : null,
        serverTabs: widget.api.isRemote ? _tabStates(_feedTabs) : null,
        onLoadTab: widget.api.isRemote
            ? (filter, {bool more = false}) => _loadFeedTab(filter, more: more)
            : null,
        onDeleteStory: widget.api.isRemote ? _handleDeleteStory : null,
        onChangeStoryPrivacy: widget.api.isRemote ? _handleStoryPrivacy : null,
        onReactToStory: widget.api.isRemote ? _reactToStory : null,
        onReplyToStory: widget.api.isRemote ? _replyToStory : null,
        audio: widget.audio,
      ),
      ExploreScreen(
        posts: explorePosts,
        onRefresh: widget.api.isRemote ? _refreshAll : null,
        onLoadMore: widget.api.isRemote ? _loadMoreExplore : null,
        interactions: widget.api.isRemote ? _interactions : null,
        onCommentCountChanged: (postId, count) => setState(
          () => _replacePost(postId, (post) => post.copyWith(comments: count)),
        ),
        onOpenMessages: _openMessages,
        savedPostIds: _savedPostIds,
        onToggleSave: widget.api.isRemote ? _handleToggleSave : null,
        searchVideos: widget.api.isRemote
            ? (query, cursor) =>
                  _guard(() => widget.api.searchVideos(query, cursor: cursor))
            : null,
      ),
      FriendsScreen(
        users: _users,
        currentUser: _currentUser,
        pendingUserIds: _pendingFriendIds,
        onSendFriendRequest: widget.api.isRemote
            ? _handleSendFriendRequest
            : null,
        requests: _friendRequests,
        onAcceptRequest: _handleAcceptRequest,
        onDeclineRequest: _handleDeclineRequest,
        onOpenProfile: widget.api.isRemote ? _openProfile : null,
        onRefresh: widget.api.isRemote ? _refreshAll : null,
        onSearchUsers: widget.api.isRemote
            ? (query, cursor) => _guard(
                () => widget.api.searchUsers(query: query, cursor: cursor),
              )
            : null,
        onLoadMore: widget.api.isRemote ? _loadMoreUsers : null,
        onLoadSuggestions: widget.api.isRemote
            ? (cursor) =>
                  _guard(() => widget.api.loadSuggestions(cursor: cursor))
            : null,
      ),
      CreatePostScreen(
        currentUser: _currentUser,
        onPostCreated: _handleAddPost,
        onPickPhoto: widget.api.isRemote ? _pickPhoto : null,
        onPickVideo: widget.api.isRemote ? _pickVideo : null,
        onVideoPostCreated: widget.api.isRemote ? _handleAddVideoPost : null,
        onPhotosPostCreated: widget.api.isRemote ? _handleAddPhotosPost : null,
      ),
      NotificationsScreen(
        notifications: _notifications,
        onNotificationTap: _handleNotificationTap,
        onRefresh: widget.api.isRemote ? _refreshAll : null,
        onLoadMore: widget.api.isRemote ? _loadMoreNotifications : null,
        onMarkAllRead: _openNotifications,
        serverTabs: widget.api.isRemote ? _tabStates(_notificationTabs) : null,
        onLoadTab: widget.api.isRemote
            ? (category, {bool more = false}) =>
                  _loadNotificationTab(category, more: more)
            : null,
      ),
      ProfileScreen(
        posts: _posts,
        user: _currentUser,
        note: widget.api.isRemote
            ? _notes.where((n) => n.user.id == _currentUser.id).firstOrNull
            : null,
        audio: widget.audio,
        hasStories:
            widget.api.isRemote &&
            _stories.any((s) => s.user.id == _currentUser.id),
        onOpenStories: widget.api.isRemote
            ? () => _openStoriesOf(_currentUser)
            : null,
        friends: _users
            .where((u) => u.isFriend && u.id != _currentUser.id)
            .toList(),
        onOpenProfile: widget.api.isRemote ? _openProfile : null,
        loadPhotos: widget.api.isRemote
            ? (cursor) => _guard(
                () =>
                    widget.api.loadUserPhotos(_currentUser.id, cursor: cursor),
              )
            : null,
        loadFriends: widget.api.isRemote
            ? (cursor) => _guard(
                () =>
                    widget.api.loadUserFriends(_currentUser.id, cursor: cursor),
              )
            : null,
        onChangeCover: widget.api.isRemote ? _changeCover : null,
        onOpenFollowers: widget.api.isRemote
            ? () => showFollowListSheet(
                context,
                title: 'Người theo dõi',
                loadUsers: (cursor) =>
                    widget.api.loadFollowers(_currentUser.id, cursor: cursor),
                onOpenProfile: _openProfile,
              )
            : null,
        onOpenFollowing: widget.api.isRemote
            ? () => showFollowListSheet(
                context,
                title: 'Đang theo dõi',
                loadUsers: (cursor) =>
                    widget.api.loadFollowing(_currentUser.id, cursor: cursor),
                onOpenProfile: _openProfile,
              )
            : null,
        onEditProfile: _openEditProfile,
        onOpenSaved: _openSavedPosts,
        onVerifyEmail: widget.api.isRemote && !_currentUser.emailVerified
            ? _openVerifyEmail
            : null,
        onLogout: widget.api.isRemote ? () => widget.onLogout() : null,
      ),
    ];

    return Scaffold(
      body: Stack(
        children: [
          IndexedStack(index: _selectedIndex, children: screens),
          const YoutubeMiniPlayerOverlay(),
        ],
      ),
      bottomNavigationBar: SocialBottomNav(
        currentIndex: _selectedIndex,
        unreadNotificationCount: _unreadNotificationCount,
        onTap: _handleTabTap,
      ),
    );
  }
}

/// What MainScreen remembers about one server-backed tab.
class _ServerTab {
  Set<String>? ids;
  String? cursor;
  bool loading = false;
  String? error;
}
