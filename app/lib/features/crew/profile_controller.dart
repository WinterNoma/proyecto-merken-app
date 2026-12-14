import 'package:flutter/foundation.dart';

import '../../platform/pulsys_api.dart';
import '../history/history_visit.dart';

enum DemoFeedback { loaded, removed, realDataPresent, loadFailed, clearFailed }

final class ProfileController extends ChangeNotifier {
  ProfileController(this._api, {this.onHistoryChange});

  final VoidCallback? onHistoryChange;

  final PulsysApi _api;
  HealthOverview? _overview;
  DemoFeedback? _feedback;
  bool _loading = false;
  bool _refreshRequested = false;
  bool _mutatingDemo = false;
  bool _disposed = false;

  HealthOverview? get overview => _overview;
  DemoFeedback? get feedback => _feedback;
  bool get loading => _loading;
  bool get mutatingDemo => _mutatingDemo;

  Future<void> refresh() async {
    if (_disposed) return;
    _feedback = null;
    if (_loading) {
      _refreshRequested = true;
      return;
    }
    if (_mutatingDemo) return;
    await _refreshProfile();
  }

  Future<void> loadDemo(DemoScenario scenario) async {
    if (_overview?.canLoadDemo != true) return;
    await _updateDemo(scenario: scenario);
  }

  Future<void> clearDemo() async {
    if (_overview?.isDemo != true) return;
    await _updateDemo();
  }

  Future<void> _updateDemo({DemoScenario? scenario}) async {
    if (_disposed || _mutatingDemo || _loading) return;
    _mutatingDemo = true;
    _feedback = null;
    notifyListeners();
    try {
      await observeDemoWrite(
        () => scenario == null
            ? _api.journal.clearDemo()
            : _api.journal.loadScenario(scenario),
        onHistoryChange: onHistoryChange,
      );
      _feedback = scenario == null ? DemoFeedback.removed : DemoFeedback.loaded;
    } on ApiError catch (error) {
      _feedback = error.code == 'real_data_present'
          ? DemoFeedback.realDataPresent
          : _failureFeedback(scenario);
    } catch (_) {
      _feedback = _failureFeedback(scenario);
    }
    if (_disposed) return;
    await _refreshProfile();
    _mutatingDemo = false;
    if (!_disposed) notifyListeners();
  }

  DemoFeedback _failureFeedback(DemoScenario? scenario) =>
      scenario == null ? DemoFeedback.clearFailed : DemoFeedback.loadFailed;

  Future<void> _refreshProfile() async {
    _overview = null;
    _loading = true;
    notifyListeners();
    do {
      _refreshRequested = false;
      await _readProfile();
    } while (_refreshRequested && !_disposed);
    _loading = false;
    if (!_disposed) notifyListeners();
  }

  Future<void> _readProfile() async {
    try {
      final snapshot = await _api.zoneStatus();
      if (!_refreshRequested && !_disposed) _overview = snapshot.overview;
    } catch (_) {
      _overview = null;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
