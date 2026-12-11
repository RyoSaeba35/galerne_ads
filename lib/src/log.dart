import 'package:flutter/foundation.dart';

/// Debug-only logging (silent in release builds).
void adLog(String message) {
  if (kDebugMode) debugPrint('[ads] $message');
}
