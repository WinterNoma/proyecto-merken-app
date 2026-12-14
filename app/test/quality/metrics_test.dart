import 'package:flutter_test/flutter_test.dart';

import '../../tool/quality/metrics.dart';

void main() {
  test('physical lines include comments, blank lines and annotations', () {
    const source = '''
// Pulse

class Pulse {
  Pulse(this.bpm);
  Pulse.resting()
      : bpm = 70;
  final int bpm;
  @override
  String toString() =>
      bpm.toString();
}
''';
    for (final text in [source, source.trimRight().replaceAll('\n', '\r\n')]) {
      final measures = measureDart('lib/pulse.dart', text);
      final file = measures.singleWhere((m) => m.metric == Metric.fileLines);
      expect(file.value, 11);
      expect(_measurements(measures, Metric.functionLines), {
        'Pulse.new': 1,
        'Pulse.resting': 2,
        'Pulse.toString': 3,
      });
      expect(measures.firstWhere((m) => m.symbol == 'Pulse.toString').line, 8);
    }
  });

  test('test registration keeps depth and stable case identities', () {
    const source = '''
void main() {
  if (enabled) {
    testWidgets('restores a reading', (tester) async {
      await tester.pump();
    });
  }
  test('rejects a duplicate', () {});
}
''';
    for (final text in [source, '\n\n$source']) {
      final measures = measureDart('test/pulse_test.dart', text);
      expect(_measurements(measures, Metric.functionLines), {
        'main.testWidgets(restores a reading)': 3,
        'main.test(rejects a duplicate)': 1,
      });
      expect(_measurements(measures, Metric.controlDepth)['main'], 1);
    }
    final app = measureDart('lib/main.dart', source);
    expect(_measurements(app, Metric.functionLines)['main'], 8);
  });

  test('a nested function and callback each start a new control scope', () {
    final measures = measureDart('lib/read.dart', '''
void read() {
  if (enabled) {
    for (final point in history) {
      void save() {
        if (point.valid) persist(point);
      }
      queue.add(() {
        if (ready) save();
      });
    }
  }
}
''');
    expect(_measurements(measures, Metric.controlDepth), {
      'read': 2,
      'read.save': 1,
      'read.add(callback)': 1,
    });
  });

  test('registration groups keep depth and measure each nested case', () {
    const source = '''
void main() {
  group('pulse', () {
    for (final point in history) {
      testWidgets('shows reading', (tester) async {
        if (point.valid) await tester.pump();
      });
    }
    test('retries', () {});
  });
}
''';
    const group = 'main.group(pulse)';
    const reading = '$group.testWidgets(shows reading)';
    const retry = '$group.test(retries)';
    for (final folder in ['test/widgets', 'integration_test']) {
      final measures = measureDart('$folder/pulse_test.dart', source);
      expect(_measurements(measures, Metric.functionLines), {
        reading: 3,
        retry: 1,
      });
      expect(_measurements(measures, Metric.controlDepth), {
        'main': 0,
        group: 1,
        reading: 1,
        retry: 0,
      });
    }
    for (final path in ['lib/pulse_test.dart', 'test/support/pulse.dart']) {
      final lengths = _measurements(
        measureDart(path, source),
        Metric.functionLines,
      );
      expect(lengths['main'], 10);
      expect(lengths[group], 8);
    }
  });

  test('a group mixing setup logic and registration remains measurable', () {
    final measures = measureDart('test/pulse_test.dart', '''
void main() {
  group('pulse', () {
    prepareReadings();
    test('saves', () {});
  });
}
''');
    expect(_measurements(measures, Metric.functionLines), {
      'main.group(pulse)': 4,
      'main.group(pulse).test(saves)': 1,
    });
  });

  test(
    'control depth counts nested branches and treats else if as siblings',
    () {
      final measures = measureDart('lib/alerts.dart', '''
void evaluate() {
  if (disabled) return;
  else if (pending) return;
  else if (ready) {
    try {
      while (waiting) tick();
    } catch (error) {
      switch (error) {
        default:
          for (final item in items) {
            if (item.isPending) retry(item);
          }
      }
    }
  }
}
''');
      expect(_measurements(measures, Metric.controlDepth), {'evaluate': 5});
    },
  );

  test('widget composition adds no control levels, collection branches do', () {
    final measures = measureDart('lib/view.dart', '''
class Overview {
  Widget build() => Material(child: Center(child: Column(children: [
    if (loading) Spinner()
    else if (ready) ...[for (final row in rows) Card(child: Label(row))],
  ])));
}
''');
    expect(_measurements(measures, Metric.controlDepth), {'Overview.build': 2});
  });

  test('invalid Dart reports its path and fails before returning counts', () {
    expect(
      () => measureDart('lib/broken.dart', 'void broken( {'),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('lib/broken.dart'),
        ),
      ),
    );
  });
}

Map<String, int> _measurements(List<Measurement> measures, Metric metric) => {
  for (final measure in measures)
    if (measure.metric == metric) measure.symbol: measure.value,
};
