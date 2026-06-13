import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../services/auth_service.dart';
import '../services/cloud_service.dart';
import '../theme/app_theme.dart';
import 'public_profile_screen.dart';

class ChatScreen extends StatefulWidget {
  final String friendUid;
  final String friendName;

  const ChatScreen({
    super.key,
    required this.friendUid,
    required this.friendName,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _cloudService = CloudService();
  final _authService = AuthService();
  final _messageController = TextEditingController();
  final _focusNode = FocusNode();
  bool _showEmojiPicker = false;
  
  // Typing status states
  Timer? _typingDebounce;
  bool _isTyping = false;

  @override
  void initState() {
    super.initState();
    _cloudService.markChatAsRead(widget.friendUid);
    _messageController.addListener(_onTextChanged);
    _focusNode.addListener(() {
      if (_focusNode.hasFocus) {
        setState(() {
          _showEmojiPicker = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _messageController.removeListener(_onTextChanged);
    _typingDebounce?.cancel();
    if (_isTyping) {
      _cloudService.setTypingStatus(widget.friendUid, false);
    }
    _messageController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    final text = _messageController.text;
    if (text.isEmpty && _isTyping) {
      _isTyping = false;
      _typingDebounce?.cancel();
      _cloudService.setTypingStatus(widget.friendUid, false);
      return;
    }

    if (text.isNotEmpty && !_isTyping) {
      _isTyping = true;
      _cloudService.setTypingStatus(widget.friendUid, true);
    }
    
    _typingDebounce?.cancel();
    _typingDebounce = Timer(const Duration(seconds: 2), () {
      if (_isTyping) {
        _isTyping = false;
        _cloudService.setTypingStatus(widget.friendUid, false);
      }
    });
  }

  void _toggleEmojiPicker() {
    if (_showEmojiPicker) {
      _focusNode.requestFocus();
    } else {
      _focusNode.unfocus();
    }
    setState(() {
      _showEmojiPicker = !_showEmojiPicker;
    });
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    _messageController.clear();
    
    _typingDebounce?.cancel();
    if (_isTyping) {
      _isTyping = false;
      _cloudService.setTypingStatus(widget.friendUid, false);
    }

    try {
      await _cloudService.sendMessage(widget.friendUid, text);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mengirim pesan: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Widget _buildTypingBubble() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant.withValues(alpha: 0.6),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomLeft: Radius.zero,
            bottomRight: Radius.circular(16),
          ),
        ),
        child: const TypingIndicator(),
      ),
    );
  }

  Widget _buildEmojiPicker() {
    if (!_showEmojiPicker) return const SizedBox.shrink();

    final categories = {
      'Populer': [
        '😀', '😃', '😄', '😁', '😆', '😅', '😂', '🤣', '😊', '😇', 
        '🙂', '🙃', '😉', '😌', '😍', '🥰', '😘', '😗', '😙', '😚', 
        '😋', '😛', '😝', '😜', '🤪', '🤨', '🧐', '🤓', '😎', '🤩', 
        '🥳', '😏', '😒', '😞', '😔', '😟', '😕', '🙁', '☹️', '😣'
      ],
      'Musik & Reaksi': [
        '🎵', '🎶', '🎧', '🎤', '🎸', '🎹', '🥁', '🎷', '🎺', '🎻',
        '🎚️', '🎛️', '🎙️', '📻', '❤️', '🧡', '💛', '💚', '💙', '💜',
        '🖤', '🤍', '🤎', '💖', '💗', '💓', '💞', '💕', '🔥', '✨',
        '👍', '👎', '👊', '✊', '🤛', '🤜', '🤞', '✌️', '🤟', '🤘'
      ],
      'Ekspresi': [
        '😢', '😭', '😤', '😠', '😡', '🤬', '🤯', '😳', '🥵', '🥶',
        '😱', '😨', '😰', '😥', '😓', '🤔', '🫣', '🤫', '🫡', '🤥',
        '😶', '😐', '😑', '😬', '🙄', '😯', '😦', '😧', '😮', '😲',
        '🥱', '😴', '🤤', '😪', '😵', '😵‍💫', '🤐', '🥴', '🤢', '🤮'
      ],
    };

    return DefaultTabController(
      length: categories.length,
      child: Container(
        height: 250,
        color: AppColors.surface,
        child: Column(
          children: [
            TabBar(
              dividerColor: Colors.transparent,
              indicatorColor: AppColors.primary,
              labelColor: AppColors.primary,
              unselectedLabelColor: AppColors.onSurface.withValues(alpha: 0.6),
              tabs: categories.keys.map((name) => Tab(text: name)).toList(),
            ),
            Expanded(
              child: TabBarView(
                children: categories.values.map((emojis) {
                  return GridView.builder(
                    padding: const EdgeInsets.all(12),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 8,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                    ),
                    itemCount: emojis.length,
                    itemBuilder: (context, index) {
                      final emoji = emojis[index];
                      return GestureDetector(
                        onTap: () {
                          final text = _messageController.text;
                          final selection = _messageController.selection;
                          final cursorPosition = selection.baseOffset;
                          
                          if (cursorPosition >= 0) {
                            final newText = text.replaceRange(
                              selection.start,
                              selection.end,
                              emoji,
                            );
                            _messageController.text = newText;
                            _messageController.selection = TextSelection.collapsed(
                              offset: cursorPosition + emoji.length,
                            );
                          } else {
                            _messageController.text = text + emoji;
                          }
                        },
                        child: Center(
                          child: Text(
                            emoji,
                            style: const TextStyle(fontSize: 24),
                          ),
                        ),
                      );
                    },
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = _authService.currentUser;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: StreamBuilder<DocumentSnapshot>(
          stream: _cloudService.getChatStream(widget.friendUid),
          builder: (context, chatSnapshot) {
            final chatData = chatSnapshot.data?.data() as Map<String, dynamic>?;
            final typingMap = chatData?['typing'] as Map<String, dynamic>?;
            final isPartnerTyping = typingMap?[widget.friendUid] as bool? ?? false;

            return GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PublicProfileScreen(
                      uid: widget.friendUid,
                      fallbackName: widget.friendName,
                    ),
                  ),
                );
              },
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(widget.friendName),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.info_outline,
                          size: 16,
                          color: AppColors.onSurface.withValues(alpha: 0.7),
                        ),
                      ],
                    ),
                    if (isPartnerTyping)
                      Padding(
                        padding: const EdgeInsets.only(top: 2.0),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'sedang mengetik',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.primary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(width: 4),
                            SizedBox(
                              width: 12,
                              height: 6,
                              child: Row(
                                children: List.generate(3, (i) {
                                  return Container(
                                    margin: const EdgeInsets.symmetric(horizontal: 0.5),
                                    width: 3,
                                    height: 3,
                                    decoration: BoxDecoration(
                                      color: AppColors.primary,
                                      shape: BoxShape.circle,
                                    ),
                                  )
                                  .animate(onPlay: (c) => c.repeat())
                                  .moveY(
                                    begin: 0,
                                    end: -3,
                                    duration: 300.ms,
                                    delay: (i * 150).ms,
                                    curve: Curves.easeInOut,
                                  )
                                  .then()
                                  .moveY(
                                    begin: -3,
                                    end: 0,
                                    duration: 300.ms,
                                    curve: Curves.easeInOut,
                                  );
                                }),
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
        ),
      ),
      body: currentUser == null
          ? const Center(child: Text('Silakan login terlebih dahulu.'))
          : Column(
              children: [
                // Messages area
                Expanded(
                  child: StreamBuilder<QuerySnapshot>(
                    stream: _cloudService.getMessagesStream(widget.friendUid),
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return Center(child: Text('Error: ${snapshot.error}'));
                      }
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }

                      final docs = snapshot.data?.docs ?? [];
                      if (docs.isNotEmpty) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          _cloudService.markChatAsRead(widget.friendUid);
                        });
                      }
                      
                      return StreamBuilder<DocumentSnapshot>(
                        stream: _cloudService.getChatStream(widget.friendUid),
                        builder: (context, chatSnapshot) {
                          final chatData = chatSnapshot.data?.data() as Map<String, dynamic>?;
                          final typingMap = chatData?['typing'] as Map<String, dynamic>?;
                          final isPartnerTyping = typingMap?[widget.friendUid] as bool? ?? false;

                          if (docs.isEmpty && !isPartnerTyping) {
                            return Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.chat_bubble_outline, size: 48, color: AppColors.onSurface.withValues(alpha: 0.4)),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Kirim pesan pertama Anda untuk memulai obrolan!',
                                    style: TextStyle(color: AppColors.onSurface, fontSize: 13),
                                  ),
                                ],
                              ),
                            );
                          }

                          return ListView.builder(
                            padding: const EdgeInsets.all(16),
                            reverse: true, // message list flows bottom to top
                            itemCount: docs.length + (isPartnerTyping ? 1 : 0),
                            itemBuilder: (context, index) {
                              if (isPartnerTyping && index == 0) {
                                return _buildTypingBubble();
                              }

                              final docIndex = isPartnerTyping ? index - 1 : index;
                              final doc = docs[docIndex];
                              final data = doc.data() as Map<String, dynamic>;
                              final senderId = data['senderId'] as String? ?? '';
                              final text = data['text'] as String? ?? '';
                              final timestamp = data['timestamp'] as Timestamp?;

                              final isMe = senderId == currentUser.uid;
                              
                              // Format time
                              String timeStr = '';
                              if (timestamp != null) {
                                final dt = timestamp.toDate();
                                timeStr = DateFormat('HH:mm').format(dt);
                              }

                              return Align(
                                alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  constraints: BoxConstraints(
                                    maxWidth: MediaQuery.of(context).size.width * 0.75,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isMe
                                        ? AppColors.primary
                                        : AppColors.surfaceVariant.withValues(alpha: 0.6),
                                    borderRadius: BorderRadius.only(
                                      topLeft: const Radius.circular(16),
                                      topRight: const Radius.circular(16),
                                      bottomLeft: isMe ? const Radius.circular(16) : Radius.zero,
                                      bottomRight: isMe ? Radius.zero : const Radius.circular(16),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        text,
                                        style: TextStyle(
                                          color: isMe ? Colors.white : AppColors.onBackground,
                                          fontSize: 14,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        timeStr,
                                        style: TextStyle(
                                          color: isMe
                                              ? Colors.white.withValues(alpha: 0.6)
                                              : AppColors.onSurface.withValues(alpha: 0.6),
                                          fontSize: 10,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        }
                      );
                    },
                  ),
                ),

                // Text Input area
                SafeArea(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      border: Border(top: BorderSide(color: AppColors.divider.withValues(alpha: 0.3))),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          icon: Icon(
                            _showEmojiPicker ? Icons.keyboard : Icons.sentiment_satisfied_alt,
                            color: AppColors.onSurface.withValues(alpha: 0.7),
                          ),
                          onPressed: _toggleEmojiPicker,
                        ),
                        Expanded(
                          child: TextField(
                            focusNode: _focusNode,
                            controller: _messageController,
                            style: TextStyle(color: AppColors.onBackground),
                            decoration: InputDecoration(
                              hintText: 'Tulis pesan...',
                              hintStyle: TextStyle(color: AppColors.onSurface.withValues(alpha: 0.6)),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                            ),
                            onSubmitted: (_) => _sendMessage(),
                          ),
                        ),
                        CircleAvatar(
                          backgroundColor: AppColors.primary,
                          radius: 20,
                          child: IconButton(
                            icon: const Icon(Icons.send, color: Colors.white, size: 18),
                            onPressed: _sendMessage,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                _buildEmojiPicker(),
              ],
            ),
    );
  }
}

class TypingIndicator extends StatelessWidget {
  const TypingIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildDot(0),
        const SizedBox(width: 4),
        _buildDot(1),
        const SizedBox(width: 4),
        _buildDot(2),
      ],
    );
  }

  Widget _buildDot(int index) {
    return Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(
        color: AppColors.onSurface.withValues(alpha: 0.6),
        shape: BoxShape.circle,
      ),
    )
    .animate(onPlay: (controller) => controller.repeat())
    .moveY(
      begin: 0,
      end: -6,
      duration: 300.ms,
      delay: (index * 150).ms,
      curve: Curves.easeInOut,
    )
    .then()
    .moveY(
      begin: -6,
      end: 0,
      duration: 300.ms,
      curve: Curves.easeInOut,
    );
  }
}
