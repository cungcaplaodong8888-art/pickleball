import 'package:flutter/material.dart';

// user_albums table not in current schema — stub for future use
class AlbumProvider extends ChangeNotifier {
  final List<dynamic> albums = [];
  bool get isLoading => false;
}
