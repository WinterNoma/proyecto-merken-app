enum EvaluationStatus { notEvaluated, stable, change, alarm }

enum NotEvaluatedReason { noData, tooFewData, stale, notApplicable }

enum TrendDirection { up, down }

enum EscalationLevel { continueReading, selfCare, flagForGround, urgent }

enum SourceKind { published, approvedProtocol, demoHeuristic }

enum BodyZone {
  head,
  neck,
  chest,
  abdomen,
  back,
  leftArm,
  rightArm,
  leftHand,
  rightHand,
  leftLeg,
  rightLeg,
  leftFoot,
  rightFoot,
  other,
}

enum Indicator {
  heartRate,
  bloodPressure,
  bodyTemperature,
  glucose,
  sleep,
  mood,
  oxygenInBlood,
  spaceRadiation,
  distanceFromEarth,
  nutrition,
  symptom,
}

enum SleepQuality { poor, fair, good }

enum EventKind {
  needHelp,
  syncope,
  visualFieldLoss,
  suspectedClot,
  feelingReport,
}

enum Certainty { symptom, suspicion }

enum EventPriority { urgent, normal }

enum EventState { localOnly, pending, failed, unknown }

enum DemoScenario { routine, persistentChange, alarmEvent }
