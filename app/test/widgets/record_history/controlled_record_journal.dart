import 'dart:async';

import 'package:pulsys/platform/pulsys_api.dart';

import '../../fakes/fake_journal_api.dart';

class ControlledRecordJournal extends FakeJournalApi {
  ControlledRecordJournal({required super.records, super.clock});

  bool failNext = false;
  Completer<void>? holdNext;

  @override
  Future<List<RecordPoint>> listRecords(RecordQuery query) async {
    if (failNext) {
      failNext = false;
      throw const ApiError(
        code: ApiErrorCodes.storageError,
        message: 'Unavailable in fixture',
      );
    }
    final held = holdNext;
    holdNext = null;
    if (held != null) await held.future;
    return super.listRecords(query);
  }
}
