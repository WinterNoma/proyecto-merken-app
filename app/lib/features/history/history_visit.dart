import 'dart:async';

import 'package:flutter/foundation.dart';

enum HistoryChange { unchanged, possible }

Future<void> observeHistoryVisit({
  required Future<void> Function(VoidCallback onHistoryChange) open,
  required Future<void> Function(HistoryChange change) refresh,
}) async {
  var change = HistoryChange.unchanged;
  var returned = false;
  await open(() {
    // A native save can complete after the route has left the navigator.
    if (returned) {
      unawaited(refresh(HistoryChange.possible));
    } else {
      change = HistoryChange.possible;
    }
  });
  returned = true;
  await refresh(change);
}
