import 'package:pulsys/platform/pulsys_api.dart';

class FakeJournalApi implements JournalApi {
  FakeJournalApi({
    List<RecordPoint> records = const [],
    List<EventPoint> events = const [],
    DateTime Function()? clock,
  }) : _records = {for (final point in records) point.recordId: point},
       _events = {for (final point in events) point.eventId: point},
       _clock = clock ?? DateTime.now;

  static const _local = LocalPulseTarget(storeId: 'fake-journal');
  static const _demo = DemoTarget(generation: 'fake-journal-demo');

  final Map<String, RecordPoint> _records;
  final Map<String, EventPoint> _events;
  final DateTime Function() _clock;
  final Map<String, ManualReceipt> _receipts = {};
  int _nextEntity = 1;

  final List<RecordInput> preparedRecords = [];
  final List<ExportReceipt> copyRequests = [];
  ExportCopyResult copyResult = ExportCopyResult.saved;
  ApiError? copyError;
  final List<EventInput> preparedEvents = [];
  final List<({PreparedAction action, bool approved})> confirmedActions = [];
  final List<PreparedAction> cancelledActions = [];
  final List<RecordQuery> recordQueries = [];
  final List<int> eventLimits = [];
  final List<DemoScenario> loadedScenarios = [];
  final List<bool> exportTelemetryRequests = [];
  int recoveryCalls = 0;
  int clearDemoCalls = 0;
  ManualRecovery recovery = const NoPendingAction();

  bool get _hasDemo =>
      _records.values.any((point) => point.isDemo) ||
      _events.values.any((point) => point.isDemo);

  @override
  Future<PreparedAction> prepareRecord(RecordInput input) async {
    preparedRecords.add(input);
    final replaced = _replacement(input);
    final isDemo = replaced?.isDemo == true;
    final demoToReplace = !isDemo && _hasDemo ? _demo : null;
    return PreparedAction(
      key: input.key,
      atUtc: input.measuredAtUtc ?? _clock(),
      content: RecordContent(
        value: input.value,
        note: input.note,
        replaces: input.replaces,
      ),
      target: isDemo ? const DemoPulseTarget(demo: _demo) : _local,
      correctionRootId: replaced?.rootId,
      demoToReplace: demoToReplace,
      warnings: const [],
      confirmation: demoToReplace == null
          ? PulseConfirmation.notRequired
          : PulseConfirmation.requiredReview,
    );
  }

  RecordPoint? _replacement(RecordInput input) {
    final id = input.replaces;
    if (id == null) return null;
    final point = _records[id];
    if (point == null) {
      throw const ApiError(
        code: ApiErrorCodes.notFound,
        field: ApiFields.replaces,
        message: 'The record to correct does not exist.',
      );
    }
    if (point.value.indicator != input.value.indicator ||
        _zone(point.value) != _zone(input.value)) {
      throw const ApiError(
        code: ApiErrorCodes.invalidValue,
        field: ApiFields.replaces,
        message: 'The correction must stay in its series.',
      );
    }
    return point;
  }

  @override
  Future<PreparedAction> prepareEvent(EventInput input) async {
    preparedEvents.add(input);
    return PreparedAction(
      key: input.key,
      atUtc: input.occurredAtUtc ?? _clock(),
      content: EventContent(
        kind: input.kind,
        message: input.message,
        bodyZone: input.bodyZone,
      ),
      target: _local,
      demoToReplace: _hasDemo ? _demo : null,
      warnings: const [],
      confirmation: PulseConfirmation.requiredReview,
    );
  }

  @override
  Future<ManualOutcome> confirmAction(
    PreparedAction action, {
    bool approved = false,
  }) async {
    confirmedActions.add((action: action, approved: approved));
    final existing = _receipts[action.key];
    if (existing != null) return ActionSaved(existing);
    if (!approved &&
        (action.requiresConfirmation || action.content is EventContent)) {
      recovery = RecoveredReview(action);
      return ReviewRequired(action);
    }
    if (action.demoToReplace != null) _removeDemoFixtures();

    final content = action.content;
    final isDemo = action.target is DemoPulseTarget;
    final isRecord = content is RecordContent;
    final entityId = _nextId(isRecord: isRecord);
    final receipt = ManualReceipt(
      key: action.key,
      entityId: entityId,
      rootId: isRecord ? action.correctionRootId ?? entityId : null,
      content: content,
      source: _recordSource(content, action.atUtc),
      atUtc: action.atUtc,
      loggedAtUtc: _clock(),
      isDemo: isDemo,
      outboxState: isDemo
          ? PulseOutboxState.localOnly
          : PulseOutboxState.pending,
    );
    switch (content) {
      case RecordContent():
        _saveRecord(receipt, content);
      case EventContent():
        _saveEvent(receipt, content);
    }
    _receipts[action.key] = receipt;
    _clearReview(action.key);
    return ActionSaved(receipt);
  }

  String _nextId({required bool isRecord}) {
    final kind = isRecord ? 'record' : 'event';
    var id = 'fake-$kind-${_nextEntity++}';
    while (_records.containsKey(id) || _events.containsKey(id)) {
      id = 'fake-$kind-${_nextEntity++}';
    }
    return id;
  }

  RecordSource? _recordSource(ActionContent content, DateTime atUtc) {
    if (content is! RecordContent) return null;
    final replaced = _records[content.replaces];
    return replaced != null &&
            replaced.source.isObservationTime &&
            replaced.measuredAtUtc == atUtc
        ? RecordSource.simulatedFeedCorrection
        : RecordSource.form;
  }

  void _saveRecord(ManualReceipt receipt, RecordContent content) {
    final rootId = receipt.rootId ?? receipt.entityId;
    _records.updateAll(
      (id, point) => point.rootId == rootId && !point.futureTimestamp
          ? RecordPoint(
              recordId: id,
              rootId: rootId,
              replaces: point.replaces,
              value: point.value,
              note: point.note,
              source: point.source,
              measuredAtUtc: point.measuredAtUtc,
              loggedAtUtc: point.loggedAtUtc,
              isDemo: point.isDemo,
              effective: false,
              supersededBy: receipt.entityId,
              futureTimestamp: point.futureTimestamp,
            )
          : point,
    );
    _records[receipt.entityId] = RecordPoint(
      recordId: receipt.entityId,
      rootId: rootId,
      replaces: content.replaces,
      value: content.value,
      note: content.note,
      source: receipt.source ?? RecordSource.form,
      measuredAtUtc: receipt.atUtc,
      loggedAtUtc: receipt.loggedAtUtc,
      isDemo: receipt.isDemo,
      effective: true,
      futureTimestamp: false,
    );
  }

  void _saveEvent(ManualReceipt receipt, EventContent content) {
    _events[receipt.entityId] = EventPoint(
      eventId: receipt.entityId,
      kind: content.kind,
      certainty: Certainty.symptom,
      priority: content.kind == EventKind.needHelp
          ? EventPriority.urgent
          : EventPriority.normal,
      message: content.message,
      bodyZone: content.bodyZone,
      occurredAtUtc: receipt.atUtc,
      loggedAtUtc: receipt.loggedAtUtc,
      isDemo: receipt.isDemo,
      state: receipt.isDemo ? EventState.localOnly : EventState.pending,
    );
  }

  @override
  Future<void> cancelPendingAction(PreparedAction action) async {
    cancelledActions.add(action);
    _clearReview(action.key);
  }

  void _clearReview(String key) {
    if (recovery case RecoveredReview(:final action) when action.key == key) {
      recovery = const NoPendingAction();
    }
  }

  @override
  Future<ManualRecovery> recoverAction() async {
    recoveryCalls++;
    return recovery;
  }

  @override
  Future<List<RecordPoint>> listRecords(RecordQuery query) async {
    recordQueries.add(query);
    final points = _records.values.where((point) {
      final from = query.fromUtc;
      final to = query.toUtc;
      final zone = query.bodyZone;
      final measured = point.measuredAtUtc;
      return point.value.indicator == query.indicator &&
          (zone == null || zone == _zone(point.value)) &&
          (query.includeSuperseded ||
              (point.effective && !point.futureTimestamp)) &&
          (from == null || !measured.isBefore(from)) &&
          (to == null || !measured.isAfter(to));
    });
    return _recent(
      points,
      (point) => point.measuredAtUtc,
      limit: (query.limit ?? 100).clamp(1, 2000),
    );
  }

  static BodyZone? _zone(RecordValue value) =>
      value is SymptomValue ? value.bodyZone : null;

  @override
  Future<List<EventPoint>> listEvents({int limit = 100}) async {
    eventLimits.add(limit);
    return _recent(
      _events.values,
      (point) => point.occurredAtUtc,
      limit: limit.clamp(1, 500),
    );
  }

  static List<T> _recent<T>(
    Iterable<T> points,
    DateTime Function(T) timestamp, {
    required int limit,
  }) {
    final ordered = points.indexed.toList()
      ..sort((a, b) {
        final byTime = timestamp(b.$2).compareTo(timestamp(a.$2));
        return byTime == 0 ? b.$1.compareTo(a.$1) : byTime;
      });
    return List<T>.unmodifiable(ordered.take(limit).map((entry) => entry.$2));
  }

  @override
  Future<void> loadScenario(DemoScenario scenario) async {
    loadedScenarios.add(scenario);
  }

  @override
  Future<void> clearDemo() async {
    clearDemoCalls++;
    _removeDemoFixtures();
  }

  void _removeDemoFixtures() {
    _records.removeWhere((id, point) => point.isDemo);
    _events.removeWhere((id, point) => point.isDemo);
    _receipts.removeWhere((key, receipt) => receipt.isDemo);
  }

  @override
  Future<ExportCopyResult> saveExportCopy(ExportReceipt receipt) async {
    copyRequests.add(receipt);
    if (copyError case final error?) throw error;
    return copyResult;
  }

  @override
  Future<ExportReceipt> exportJson({bool includeTelemetry = false}) async {
    exportTelemetryRequests.add(includeTelemetry);
    return ExportReceipt(
      path: 'fake-pulsys-report.json',
      generatedAtUtc: _clock(),
      bytes: 0,
      records: _records.length,
      events: _events.length,
      evaluations: 0,
      telemetry: 0,
    );
  }
}
