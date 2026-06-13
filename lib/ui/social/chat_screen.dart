import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../../core/services/app_sound_service.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../core/theme/modern_theme.dart';
import '../widgets/skeleton_loader.dart';
import '../../logic/auth_provider.dart';
import '../../logic/messages_provider.dart';
import '../../logic/friend_provider.dart';
import '../../data/models/message_model.dart';
import '../../core/utils/presence_helper.dart';

class ChatScreen extends StatefulWidget {
  final String friendId, friendName;
  final String? friendPhotoUrl;
  const ChatScreen({
    super.key,
    required this.friendId,
    required this.friendName,
    this.friendPhotoUrl,
  });
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _ctrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  bool _sending = false;
  bool _showScrollBtn = false;
  bool _sendingImage = false;
  RealtimeChannel? _typingChannel;
  Timer? _typingTimer;
  Timer? _stopTypingTimer;
  DateTime? _lastTypingSent;
  bool _isFriendTyping = false;
  int _lastMsgCount = 0;
  bool _isFirstLoad = true;

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(() {
      final show = _scrollCtrl.hasClients &&
          _scrollCtrl.position.maxScrollExtent - _scrollCtrl.offset > 300;
      if (show != _showScrollBtn && mounted) setState(() => _showScrollBtn = show);
    });
    Future.microtask(() {
      if (!mounted) return;
      final myId = context.read<AuthProvider>().user?.id;
      if (myId != null) {
        context.read<MessagesProvider>()
          ..loadConversation(myId, widget.friendId)
          ..subscribeToConversation(myId, widget.friendId);
        _setupTypingChannel(myId);
      }
    });
  }

  void _setupTypingChannel(String myId) {
    // Unique room ID based on sorted user IDs
    final roomId = widget.friendId.compareTo(myId) < 0 
        ? '${widget.friendId}_$myId' 
        : '${myId}_${widget.friendId}';
    
    _typingChannel = Supabase.instance.client.channel('chat_room:$roomId');
    _typingChannel!
      .onBroadcast(event: 'typing', callback: (payload) {
        if (payload['user_id'] != myId && mounted) {
          setState(() => _isFriendTyping = true);
          _typingTimer?.cancel();
          _typingTimer = Timer(const Duration(seconds: 5), () {
            if (mounted) setState(() => _isFriendTyping = false);
          });
        }
      })
      .onBroadcast(event: 'stop_typing', callback: (payload) {
        if (payload['user_id'] != myId && mounted) {
          setState(() => _isFriendTyping = false);
        }
      })
      .subscribe();
  }

  void _onTypingStatus() {
    final myId = context.read<AuthProvider>().user?.id;
    if (myId == null || _typingChannel == null) return;

    final now = DateTime.now();
    if (_lastTypingSent == null || now.difference(_lastTypingSent!) > const Duration(seconds: 2)) {
      _lastTypingSent = now;
      
      // Use cast to dynamic to bypass specific enum versions if they shift between updates
      // but 'broadcast' is the standard string value for the type in Supabase Realtime
      (_typingChannel as dynamic).send(
        type: 'broadcast',
        event: 'typing',
        payload: {'user_id': myId},
      );
    }

    _stopTypingTimer?.cancel();
    _stopTypingTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) {
        (_typingChannel as dynamic).send(
          type: 'broadcast',
          event: 'stop_typing',
          payload: {'user_id': myId},
        );
        _lastTypingSent = null;
      }
    });
  }

  @override
  void dispose() {
    context.read<MessagesProvider>().unsubscribe();
    _typingChannel?.unsubscribe();
    _typingTimer?.cancel();
    _stopTypingTimer?.cancel();
    _ctrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom({bool animated = true}) {
    if (!_scrollCtrl.hasClients) return;
    if (animated) {
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    } else {
      _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
    }
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _sending) return;
    final myId = context.read<AuthProvider>().user?.id;
    final messagesProvider = context.read<MessagesProvider>();
    if (myId == null) return;
    _ctrl.clear();
    setState(() => _sending = true);
    AppSoundService.play(AppSound.messageSent);
    await messagesProvider.sendMessage(
      senderId: myId, receiverId: widget.friendId, text: text,
    );
    if (mounted) {
      setState(() => _sending = false);
      (_typingChannel as dynamic)?.send(type: 'broadcast', event: 'stop_typing', payload: {'user_id': myId});
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  Future<void> _sendImage() async {
    try {
      final authProvider = context.read<AuthProvider>();
      final messagesProvider = context.read<MessagesProvider>();
      final file = await ImagePicker()
          .pickImage(source: ImageSource.gallery, imageQuality: 75);
      if (file == null) return;
      setState(() => _sendingImage = true);
      final bytes = await file.readAsBytes();
      String mimeType = 'image/jpeg', ext = 'jpg';
      if (!kIsWeb) {
        ext = file.name.split('.').last.toLowerCase();
        mimeType = ext == 'png' ? 'image/png' : 'image/jpeg';
      } else if (file.mimeType?.isNotEmpty == true) {
        mimeType = file.mimeType!;
        ext = mimeType.split('/').last == 'jpeg' ? 'jpg' : mimeType.split('/').last;
      }
      final myId = authProvider.user?.id ?? 'anon';
      final path = 'chat/$myId/${DateTime.now().millisecondsSinceEpoch}.$ext';
      await Supabase.instance.client.storage.from('post-images').uploadBinary(
        path, bytes,
        fileOptions: FileOptions(upsert: true, contentType: mimeType),
      );
      final url = Supabase.instance.client.storage
          .from('post-images').getPublicUrl(path);
      if (mounted) {
        final mid = authProvider.user?.id;
        if (mid != null) {
          await messagesProvider.sendMessage(
            senderId: mid, receiverId: widget.friendId, text: '📷 [image]$url',
          );
          if (mounted) {
            WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
          }
        }
      }
    } catch (e, stack) {
      debugPrint("ERROR: $e");
      debugPrint(stack.toString());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Lỗi kết nối. Vui lòng thử lại.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sendingImage = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final myId = context.watch<AuthProvider>().user?.id;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: ModernTheme.bg_(context),
      appBar: _ChatAppBar(
        friendId: widget.friendId,
        name: widget.friendName,
        photoUrl: widget.friendPhotoUrl,
        isFriendTyping: _isFriendTyping,
      ),
      floatingActionButton: _showScrollBtn
          ? Padding(
              padding: const EdgeInsets.only(bottom: 72),
              child: FloatingActionButton.small(
                onPressed: _scrollToBottom,
                backgroundColor: ModernTheme.accentGreen,
                child: const Icon(Icons.keyboard_arrow_down_rounded,
                    color: Colors.white, size: 22),
              ),
            )
          : null,
      body: Consumer<MessagesProvider>(
        builder: (ctx, provider, _) {
          final messages = provider.messagesWith(widget.friendId);
          
          if (messages.length > _lastMsgCount) {
             final isMe = messages.last.senderId == context.read<AuthProvider>().user?.id;
             final isNearBottom = !_scrollCtrl.hasClients || 
                 (_scrollCtrl.position.maxScrollExtent - _scrollCtrl.offset < 200);
             
             if (isMe || isNearBottom) {
               WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
             }
             _lastMsgCount = messages.length;
          }

          if (provider.isConversationLoading && _isFirstLoad && messages.isEmpty) {
            return const _MessageSkeleton();
          }

          if (!provider.isConversationLoading && _isFirstLoad) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) setState(() => _isFirstLoad = false);
            });
          }

          if (messages.isEmpty && !_isFriendTyping) {
            return _EmptyChat(name: widget.friendName);
          }

          return Column(children: [
            Expanded(
              child: ListView.builder(
                controller: _scrollCtrl,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                itemCount: messages.length,
                itemBuilder: (_, i) {
                  final msg = messages[i];
                  final isMe = msg.senderId == myId;
                  final showDate = i == 0 ||
                      messages[i].createdAt.day !=
                          messages[i - 1].createdAt.day;
                  final isLast = i == messages.length - 1 ||
                      messages[i + 1].senderId != msg.senderId ||
                      messages[i + 1].createdAt.difference(msg.createdAt).inMinutes > 2;

                  return Column(
                    key: ValueKey(msg.id),
                    children: [
                      if (showDate) _DateDivider(dt: msg.createdAt),
                      _Bubble(
                        message: msg,
                        isMe: isMe,
                        isDark: isDark,
                        isLast: isLast,
                        onLongPress: () => _showMessageActions(context, msg, isMe, myId),
                      ),
                    ],
                  );
                },
              ),
            ),
            if (_isFriendTyping)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    const _TypingDots(dotSize: 5),
                    const SizedBox(width: 8),
                    Text('${widget.friendName} đang soạn tin nhắn...', 
                        style: const TextStyle(fontSize: 12, color: Colors.grey, fontStyle: FontStyle.italic)),
                  ],
                ),
              ),
            _InputBar(
              ctrl: _ctrl,
              sending: _sending,
              sendingImage: _sendingImage,
              onSend: _send,
              onImage: _sendImage,
              onChanged: (val) => _onTypingStatus(),
            ),
          ]);
        },
      ),
    );
  }

  void _showMessageActions(BuildContext ctx, ChatMessage msg,
      bool isMe, String? myId) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: ctx,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 36, height: 4, margin: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2))),
          ListTile(
            leading: const Icon(Icons.copy_rounded, color: Colors.blue),
            title: const Text('Sao chép'),
            onTap: () {
              final text = msg.message.startsWith('📷 [image]')
                  ? msg.message.replaceFirst('📷 [image]', '')
                  : msg.message;
              Clipboard.setData(ClipboardData(text: text));
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Đã sao chép!'),
                      duration: Duration(seconds: 1),
                      behavior: SnackBarBehavior.floating));
            },
          ),
          if (isMe)
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: Colors.red),
              title: const Text('Delete', style: TextStyle(color: Colors.red)),
              onTap: () async {
                Navigator.pop(ctx);
                try {
                  final messagesProvider = context.read<MessagesProvider>();
                  await Supabase.instance.client
                      .from('messages').delete().eq('id', msg.id);
                  if (myId != null && ctx.mounted) {
                    await messagesProvider.loadConversation(myId, widget.friendId);
                  }
                } catch (e, stack) {
                  debugPrint("ERROR: $e");
                  debugPrint(stack.toString());
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(content: Text('Lỗi kết nối. Vui lòng thử lại.')),
                    );
                  }
                }
              },
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }
}

class _ChatAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String friendId;
  final String name;
  final String? photoUrl;
  final bool isFriendTyping;

  const _ChatAppBar({
    required this.friendId,
    required this.name,
    this.photoUrl,
    this.isFriendTyping = false,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext ctx) {
    final isDark = Theme.of(ctx).brightness == Brightness.dark;
    
    return AppBar(
      backgroundColor: isDark ? const Color(0xFF111827) : Colors.white,
      foregroundColor: isDark ? Colors.white : ModernTheme.textPremiumDark,
      elevation: 0,
      titleSpacing: 0,
      leading: BackButton(
          color: isDark ? Colors.white : ModernTheme.textPremiumDark),
      title: Consumer<FriendProvider>(
        builder: (context, provider, _) {
          final friendship = provider.getFriendship(friendId);
          final lastActive = friendship?.lastActiveAt;
          
          final statusText = isFriendTyping ? 'Đang soạn tin nhắn...' : PresenceHelper.getStatusText(lastActive);
          final statusColor = isFriendTyping ? ModernTheme.accentGreen : PresenceHelper.getStatusColor(lastActive);

          return Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundImage: photoUrl != null ? NetworkImage(photoUrl!) : null,
                backgroundColor: ModernTheme.accentGreen.withValues(alpha: 0.15),
                child: photoUrl == null
                    ? Text((name.isNotEmpty ? name[0].toUpperCase() : "?"),
                        style: const TextStyle(
                            color: ModernTheme.accentGreen,
                            fontWeight: FontWeight.w700,
                            fontSize: 14))
                    : null,
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  Row(
                    children: [
                      if (isFriendTyping)
                        SizedBox(width: 12, height: 12, child: _TypingDots(color: statusColor, dotSize: 3))
                      else
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                        ),
                      const SizedBox(width: 4),
                      Text(
                        statusText,
                        style: TextStyle(
                          color: statusColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  final String name;
  const _EmptyChat({required this.name});
  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            width: 72, height: 72,
            decoration: BoxDecoration(
              gradient: ModernTheme.primaryGradient,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.chat_bubble_rounded,
                color: Colors.white, size: 36),
          ),
          const SizedBox(height: 16),
          Text('Gửi lời chào đến $name!',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17,
                  color: ModernTheme.text(context))),
          const SizedBox(height: 6),
          Text('Bắt đầu cuộc trò chuyện',
              style: TextStyle(color: ModernTheme.textGray(context), fontSize: 14)),
        ]),
      );
}

class _DateDivider extends StatelessWidget {
  final DateTime dt;
  const _DateDivider({required this.dt});
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    String label;
    if (now.difference(dt).inDays == 0) {
      label = 'Today';
    } else if (now.difference(dt).inDays == 1) {
      label = 'Yesterday';
    } else {
      label = DateFormat('MMMM d, y').format(dt);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(children: [
        Expanded(child: Divider(color: Colors.grey.shade200)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(label, style: const TextStyle(color: Colors.grey, fontSize: 11)),
        ),
        Expanded(child: Divider(color: Colors.grey.shade200)),
      ]),
    );
  }
}

class _Bubble extends StatelessWidget {
  final ChatMessage message;
  final bool isMe, isDark, isLast;
  final VoidCallback onLongPress;
  const _Bubble({required this.message, required this.isMe,
      required this.isDark, required this.isLast, required this.onLongPress});

  bool get _isImage => message.message.startsWith('📷 [image]');
  String get _imageUrl => message.message.replaceFirst('📷 [image]', '');

  @override
  Widget build(BuildContext context) => Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: GestureDetector(
          onLongPress: onLongPress,
          child: Container(
            margin: EdgeInsets.only(
              bottom: isLast ? 8 : 2,
              left: isMe ? 60 : 0,
              right: isMe ? 0 : 60,
            ),
            decoration: BoxDecoration(
              color: isMe ? ModernTheme.brand
                  : isDark ? ModernTheme.surfaceD2 : Colors.white,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: Radius.circular(isMe ? 18 : (isLast ? 4 : 18)),
                bottomRight: Radius.circular(isMe ? (isLast ? 4 : 18) : 18),
              ),
              boxShadow: [BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 4, offset: const Offset(0, 2))],
            ),
            child: _isImage
                ? _ImageBubble(url: _imageUrl, isMe: isMe, dt: message.createdAt)
                : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(message.message,
                            style: TextStyle(
                              color: isMe ? Colors.white
                                  : isDark ? Colors.white : ModernTheme.textPremiumDark,
                              fontSize: 15, height: 1.35,
                            )),
                        const SizedBox(height: 3),
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(DateFormat('h:mm a').format(message.createdAt),
                              style: TextStyle(fontSize: 10,
                                  color: isMe ? Colors.white60 : Colors.grey)),
                          if (isMe) ...[
                            const SizedBox(width: 3),
                            const Icon(Icons.done_all_rounded, size: 12,
                                color: Colors.white70),
                          ],
                        ]),
                      ],
                    ),
                  ),
          ),
        ),
      );
}

class _ImageBubble extends StatelessWidget {
  final String url; final bool isMe; final DateTime dt;
  const _ImageBubble({required this.url, required this.isMe, required this.dt});
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(isMe ? 18 : 4),
          bottomRight: Radius.circular(isMe ? 4 : 18),
        ),
        child: Stack(children: [
          Container(
            width: 220,
            height: 180,
            color: Colors.grey.shade300,
          ),
          Positioned(bottom: 6, right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                  color: Colors.black54, borderRadius: BorderRadius.circular(8)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(DateFormat('h:mm a').format(dt),
                    style: const TextStyle(color: Colors.white, fontSize: 9)),
                if (isMe) ...[
                  const SizedBox(width: 3),
                  const Icon(Icons.done_all_rounded, size: 10, color: Colors.white70),
                ],
              ]),
            )),
        ]),
      );
}

class _InputBar extends StatelessWidget {
  final TextEditingController ctrl;
  final bool sending, sendingImage;
  final VoidCallback onSend, onImage;
  final ValueChanged<String>? onChanged;
  const _InputBar({
    required this.ctrl,
    required this.sending,
    required this.sendingImage,
    required this.onSend,
    required this.onImage,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF111827) : Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 8,
              offset: const Offset(0, -2),
            )
          ],
        ),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Row(
          children: [
            GestureDetector(
              onTap: sendingImage ? null : onImage,
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: ModernTheme.accentGreen.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: sendingImage
                    ? const Padding(
                        padding: EdgeInsets.all(9),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: ModernTheme.accentGreen,
                        ),
                      )
                    : const Icon(Icons.image_outlined,
                        color: ModernTheme.accentGreen, size: 18),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: TextField(
                  controller: ctrl,
                  maxLines: null,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => onSend(),
                  onChanged: onChanged,
                  style: TextStyle(color: ModernTheme.text(context), fontSize: 15),
                  decoration: InputDecoration(
                    hintText: 'Message…',
                    hintStyle: TextStyle(color: ModernTheme.textGray(context)),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    border: InputBorder.none,
                    filled: false,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: sending ? null : onSend,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: sending ? null : ModernTheme.primaryGradient,
                  color: sending ? Colors.grey.shade300 : null,
                  shape: BoxShape.circle,
                  boxShadow: sending
                      ? []
                      : [
                          BoxShadow(
                            color: ModernTheme.accentGreen.withValues(alpha: 0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          )
                        ],
                ),
                child: const Icon(Icons.send_rounded, color: Colors.white, size: 18),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageSkeleton extends StatelessWidget {
  const _MessageSkeleton();
  @override
  Widget build(BuildContext context) => ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: 8,
        itemBuilder: (_, i) {
          final isMe = i % 2 == 0;
          return Align(
            alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  SkeletonBox(
                    width: 120 + (i * 20 % 100).toDouble(),
                    height: 40,
                    borderRadius: 16,
                  ),
                  const SizedBox(height: 4),
                  const SkeletonBox(width: 40, height: 10),
                ],
              ),
            ),
          );
        },
      );
}

class _TypingDots extends StatefulWidget {
  final Color? color;
  final double dotSize;
  const _TypingDots({this.color, this.dotSize = 6});
  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 1200))..repeat();
  }
  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _ctrl,
        builder: (_, __) => Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final t = ((_ctrl.value - i * 0.33) % 1.0).clamp(0.0, 1.0);
            final op = (t < 0.5 ? t * 2 : (1 - t) * 2).clamp(0.3, 1.0);
            return Container(
              width: widget.dotSize, height: widget.dotSize,
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              decoration: BoxDecoration(
                color: (widget.color ?? Colors.grey).withValues(alpha: op),
                shape: BoxShape.circle,
              ),
            );
          }),
        ),
      );
}
