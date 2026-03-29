import 'package:flutter/material.dart';

// products table for owner use — stub
class ProductProvider extends ChangeNotifier {
  final List<dynamic> products = [];
  bool get isLoading => false;
}
