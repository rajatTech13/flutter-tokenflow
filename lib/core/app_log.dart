import 'package:flutter/foundation.dart';

class AppLog extends ChangeNotifier {
  final List<String> lines = [];

  void add(String msg) {
    final t = DateTime.now();
    final time =
        '${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';
    lines.insert(0, '[$time] $msg');
    notifyListeners();
  }

  void clear() {
    lines.clear();
    notifyListeners();
  }
}
