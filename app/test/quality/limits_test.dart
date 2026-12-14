import 'package:flutter_test/flutter_test.dart';

import '../../tool/quality/limits.dart';
import '../../tool/quality/metrics.dart';

void main() {
  for (final (metric, warning, maximum) in [
    (Metric.fileLines, 401, 600),
    (Metric.functionLines, 51, 80),
    (Metric.controlDepth, 4, 4),
  ]) {
    test('$metric distinguishes warnings, prior debt and regressions', () {
      Verdict result(int value, {int? previous}) => evaluate(
        Measurement(metric: metric, symbol: 'fixture', line: 1, value: value),
        previous: previous,
      );

      expect(result(warning - 1), Verdict.pass);
      expect(result(warning), Verdict.warn);
      expect(result(maximum), Verdict.warn);
      expect(result(maximum + 1), Verdict.fail);
      expect(result(maximum + 1, previous: maximum + 1), Verdict.existing);
      expect(result(maximum + 1, previous: maximum + 2), Verdict.existing);
      expect(result(maximum + 2, previous: maximum + 1), Verdict.fail);
    });
  }
}
