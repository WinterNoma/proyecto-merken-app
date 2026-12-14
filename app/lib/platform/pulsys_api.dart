import '../contracts/evaluation_types.dart';
import '../contracts/pulse_types.dart';

export '../contracts/api_error.dart';
export '../contracts/evaluation_types.dart';
export '../contracts/pulse_types.dart';

abstract interface class PulsysApi {
  Future<PulseRecovery> recoverPulse();

  Future<void> cancelPendingPulse(PreparedPulse action);

  Future<PreparedPulse> preparePulse(PulseInput input);

  Future<SaveOutcome> confirmPulse(PreparedPulse action);

  Future<List<PulsePoint>> effectivePulseHistory([HistoryQuery? query]);

  Future<ZoneSnapshot> zoneStatus();

  Future<void> close();
}
