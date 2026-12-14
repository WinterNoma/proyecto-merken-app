import 'metrics.dart';

typedef Limit = ({int warning, int maximum});

const limits = <Metric, Limit>{
  Metric.fileLines: (warning: 401, maximum: 600),
  Metric.functionLines: (warning: 51, maximum: 80),
  Metric.controlDepth: (warning: 4, maximum: 4),
};

enum Verdict { pass, warn, existing, fail }

Verdict evaluate(Measurement current, {int? previous}) {
  final limit = limits[current.metric]!;
  if (current.value < limit.warning) return Verdict.pass;
  if (current.value <= limit.maximum) return Verdict.warn;
  if (previous != null && current.value <= previous) return Verdict.existing;
  return Verdict.fail;
}
