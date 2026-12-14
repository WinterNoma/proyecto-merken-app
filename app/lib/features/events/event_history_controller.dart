import 'package:flutter/foundation.dart';

import '../../platform/pulsys_api.dart';

final class EventHistoryController extends ChangeNotifier {
  EventHistoryController(this._api);

  static const limit = 100;

  final PulsysApi _api;
  List<EventPoint>? _events;
  bool _loading = false;
  bool _refreshRequested = false;
  bool _failed = false;
  bool _disposed = false;

  List<EventPoint>? get events => _events;
  bool get loading => _loading;
  bool get failed => _failed;

  Future<void> refresh() async {
    if (_disposed) return;
    if (_loading) {
      _refreshRequested = true;
      return;
    }
    _loading = true;
    _failed = false;
    notifyListeners();
    do {
      _refreshRequested = false;
      await _readEvents();
    } while (_refreshRequested && !_disposed);
    _loading = false;
    if (!_disposed) notifyListeners();
  }

  Future<void> _readEvents() async {
    try {
      final events = await _api.journal.listEvents(limit: limit);
      if (!_refreshRequested && !_disposed) {
        _events = List.unmodifiable(events.take(limit));
        _failed = false;
      }
    } catch (_) {
      _failed = !_refreshRequested && !_disposed;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
