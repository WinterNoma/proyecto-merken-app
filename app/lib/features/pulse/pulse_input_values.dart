import 'dart:math';

final _utcInputPattern = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})(?::(\d{2})(?:\.(\d{1,6}))?)?Z?$',
  caseSensitive: false,
);

String formatUtcInput(DateTime value) =>
    value.toUtc().toIso8601String().substring(0, 16).replaceFirst('T', ' ');

String formatPreciseUtcInput(DateTime value) {
  final utc = value.toUtc();
  final iso = utc.toIso8601String();
  final hasFraction = utc.millisecond != 0 || utc.microsecond != 0;
  final end = hasFraction ? iso.length - 1 : (utc.second == 0 ? 16 : 19);
  return iso.substring(0, end).replaceFirst('T', ' ');
}

DateTime? parseUtcInput(String raw) {
  final match = _utcInputPattern.firstMatch(raw.trim());
  if (match == null) {
    return null;
  }
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  final hour = int.parse(match.group(4)!);
  final minute = int.parse(match.group(5)!);
  final secondsText = match.group(6);
  final second = secondsText == null ? 0 : int.parse(secondsText);

  final candidate = DateTime.utc(year, month, day, hour, minute, second);
  if (candidate.year != year ||
      candidate.month != month ||
      candidate.day != day ||
      candidate.hour != hour ||
      candidate.minute != minute ||
      candidate.second != second) {
    return null;
  }
  final fraction = match.group(7);
  return fraction == null
      ? candidate
      : candidate.add(
          Duration(microseconds: int.parse(fraction.padRight(6, '0'))),
        );
}

String generateUuidV4() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;

  final segments = <List<int>>[
    bytes.sublist(0, 4),
    bytes.sublist(4, 6),
    bytes.sublist(6, 8),
    bytes.sublist(8, 10),
    bytes.sublist(10),
  ];
  return segments.map(_hexBytes).join('-');
}

String _hexBytes(List<int> bytes) =>
    bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
