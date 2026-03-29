import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/auth_provider.dart';
import 'widgets/comment_section_widget.dart';

class CommentsScreen extends StatefulWidget {
  final String postId;
  final bool autofocus;
  const CommentsScreen({
    super.key, 
    required this.postId,
    this.autofocus = false,
  });

  @override
  State<CommentsScreen> createState() => _CommentsScreenState();
}

class _CommentsScreenState extends State<CommentsScreen> {
  @override
  Widget build(BuildContext context) {
    final userId = context.read<AuthProvider>().user?.id;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Bình luận',
            style: TextStyle(
                color: ModernTheme.textPremiumDark,
                fontWeight: FontWeight.bold,
                fontSize: 18)),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: ModernTheme.textPremiumDark, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        child: CommentSectionWidget(
          postId: widget.postId,
          currentUserId: userId,
          autofocus: widget.autofocus,
        ),
      ),
    );
  }
}

