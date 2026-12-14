import '../../platform/pulsys_api.dart';

sealed class RecommendationReason {
  const RecommendationReason();

  static RecommendationReason fromSnapshot(ZoneSnapshot snapshot) {
    final reasons = <RecommendationReason>[
      PulseRecommendationReason(snapshot.pulse),
      for (final zone in snapshot.zones) ZoneRecommendationReason(zone),
    ];
    for (final status in <EvaluationStatus>[
      EvaluationStatus.alarm,
      EvaluationStatus.change,
    ]) {
      for (final reason in reasons) {
        if (reason.status == status) return reason;
      }
    }
    return PulseRecommendationReason(snapshot.pulse);
  }

  EvaluationStatus get status;
}

final class PulseRecommendationReason extends RecommendationReason {
  const PulseRecommendationReason(this.evaluation);
  final PulseEvaluation evaluation;

  @override
  EvaluationStatus get status => evaluation.status;
}

final class ZoneRecommendationReason extends RecommendationReason {
  const ZoneRecommendationReason(this.zone);
  final ZoneState zone;

  @override
  EvaluationStatus get status => zone.status;
}

HealthEvaluation? overviewReason(HealthOverview overview) {
  final evaluations = <HealthEvaluation>[
    ...overview.indicators,
    ...overview.symptoms,
    ...overview.alerts,
  ];
  for (final cause in overview.worst) {
    for (final evaluation in evaluations) {
      if (evaluation.status == overview.status &&
          _sameCause(evaluation.cause, cause)) {
        return evaluation;
      }
    }
  }
  return null;
}

bool _sameCause(EvaluationCause left, EvaluationCause right) => switch ((
  left,
  right,
)) {
  (IndicatorCause(:final indicator), IndicatorCause(indicator: final other)) =>
    indicator == other,
  (SymptomCause(:final bodyZone), SymptomCause(bodyZone: final other)) =>
    bodyZone == other,
  (EventCause(:final kind), EventCause(kind: final other)) => kind == other,
  _ => false,
};
