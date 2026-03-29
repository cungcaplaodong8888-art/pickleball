import 'package:flutter/material.dart';

// events table not in current schema — stub for future use
class EventProvider extends ChangeNotifier {
  final List<dynamic> events = [];
  bool get isLoading => false;
}
