import '../contracts/crew.dart';
import '../contracts/evaluation_types.dart';
import '../contracts/journal.dart';
import '../contracts/pulse_types.dart';

export '../contracts/api_error.dart';
export '../contracts/catalog.dart';
export '../contracts/crew.dart';
export '../contracts/evaluation_types.dart';
export '../contracts/health_overview.dart';
export '../contracts/journal.dart';
export '../contracts/pulse_types.dart';
export '../contracts/record_types.dart';

abstract interface class PulsysApi {
  CrewApi get crew;
  JournalApi get journal;

  Future<PulseRecovery> recoverPulse();

  Future<void> cancelPendingPulse(PreparedPulse action);

  Future<PreparedPulse> preparePulse(PulseInput input);

  Future<SaveOutcome> confirmPulse(PreparedPulse action);

  Future<List<PulsePoint>> effectivePulseHistory([HistoryQuery? query]);

  Future<ZoneSnapshot> zoneStatus();

  Future<void> close();
}
