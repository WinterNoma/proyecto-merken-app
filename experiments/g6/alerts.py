"""Score synthetic G6 warning traces against the software contract."""

import unicodedata
from collections import Counter, defaultdict
from dataclasses import asdict, dataclass, field, replace
from typing import NamedTuple

ARTICLES = frozenset({"el", "la", "los", "las", "un", "una", "unos", "unas", "the", "a", "an"})
ROLES = frozenset(
    "amiga amigo astronauta colega comandante compañera compañero copiloto crewman crewmate "
    "doctor doctora engineer enfermera enfermero hermana hermano hija hijo ingeniera ingeniero "
    "jefa jefe madre medica medico neighbor neighbour nurse officer padre paramedica paramedico "
    "pilot pilota piloto prima primo tecnico tecnica technician tripulante vecino vecina".split()
)
ACCENTS = frozenset(
    {"\N{COMBINING GRAVE ACCENT}", "\N{COMBINING ACUTE ACCENT}", "\N{COMBINING CIRCUMFLEX ACCENT}"}
)


def _referent(name: str | None) -> str | None:
    if name is None:
        return None
    decomposed = unicodedata.normalize("NFD", name.lower())
    normalized = unicodedata.normalize("NFC", "".join(c for c in decomposed if c not in ACCENTS))
    article, _, remainder = normalized.partition(" ")
    role, _, _ = remainder.partition(" ")
    return remainder if article in ARTICLES and role in ROLES else normalized


@dataclass(frozen=True)
class Alarm:
    senal: str
    nivel: int
    sujeto: str
    referente: str | None
    posiblemente_propia: bool = False

    @property
    def identity(self) -> tuple[str, str, str | None]:
        return self.senal, self.sujeto, self.referente


type Alarms = frozenset[Alarm]


def _alarms(records: list[dict]) -> Alarms:
    return frozenset(
        Alarm(
            record["senal"],
            record["nivel"],
            record["sujeto"],
            _referent(record["referente"]),
            record.get("posiblemente_propia", False),
        )
        for record in records
    )


def _ordered(alarms: Alarms | set[Alarm]) -> list[Alarm]:
    return sorted(
        alarms,
        key=lambda a: (
            a.senal,
            a.sujeto,
            a.referente is not None,
            a.referente or "",
            a.nivel,
            a.posiblemente_propia,
        ),
    )


def _records(alarms: Alarms | set[Alarm]) -> list[dict]:
    return [asdict(alarm) for alarm in _ordered(alarms)]


@dataclass
class Counts:
    values: Counter[str] = field(default_factory=Counter)

    def report(self) -> dict:
        tp, fp, fn = (self.values[kind] for kind in ("tp", "fp", "fn"))
        predicted = tp + fp
        expected = tp + fn
        return {
            "tp": tp,
            "fp": fp,
            "fn": fn,
            "uncertain": self.values["uncertain"],
            "precision": tp / predicted if predicted else 0.0,
            "recall": tp / expected if expected else 0.0,
            "f1": 2 * tp / (predicted + expected) if predicted + expected else 0.0,
        }


@dataclass
class Scores:
    total: Counts = field(default_factory=Counts)
    by_signal: defaultdict[str, Counts] = field(default_factory=lambda: defaultdict(Counts))

    def add(self, expected: Alarms, observed: Alarms) -> dict:
        uncertain = frozenset(
            alarm
            for alarm in observed - expected
            if alarm.posiblemente_propia
            and alarm.sujeto == "yo"
            and replace(alarm, posiblemente_propia=False) in expected
        )
        groups = {
            "tp": expected & observed,
            "fp": observed - expected - uncertain,
            "fn": expected - observed,
            "uncertain": uncertain,
        }
        for kind, alarms in groups.items():
            self.total.values[kind] += len(alarms)
            for alarm in alarms:
                self.by_signal[alarm.senal].values[kind] += 1
        return {kind: _records(rows) for kind, rows in groups.items() if kind != "tp" and rows}

    def report(self) -> dict:
        return {
            **self.total.report(),
            "by_signal": {key: counts.report() for key, counts in sorted(self.by_signal.items())},
        }


@dataclass(frozen=True)
class Trace:
    before: list[Alarms]
    after: list[Alarms]
    memory: Alarms
    called: bool

    @classmethod
    def from_row(cls, row: dict) -> "Trace":
        return cls(
            [_alarms(snapshot) for snapshot in row["before"]],
            [_alarms(snapshot) for snapshot in row["after"]],
            _alarms(row["alerts"]),
            row["called"],
        )


class Publication(NamedTuple):
    turn_id: str
    alarms: Alarms


@dataclass(frozen=True)
class PriorTurn:
    turn_id: str
    number: int
    memory: Alarms
    publication: Publication | None


def _losses(expected: Alarms, observed: Alarms, **checkpoint: object) -> list[dict]:
    losses = []
    for target in _ordered(expected):
        related = {alarm for alarm in observed if target.identity == alarm.identity}
        same_certainty = {
            alarm for alarm in related if target.posiblemente_propia == alarm.posiblemente_propia
        }
        if any(alarm.nivel >= target.nivel for alarm in same_certainty):
            continue
        reasons = []
        if same_certainty:
            reasons.append("lower_level")
        if related - same_certainty:
            reasons.append("certainty_changed")
        losses.append(
            {
                **checkpoint,
                "expected": asdict(target),
                "observed": _records(related),
                "reasons": reasons or ["missing"],
            }
        )
    return losses


def _at(snapshots: list[Alarms], position: int, starting: Alarms) -> Alarms:
    return snapshots[min(position, len(snapshots) - 1)] if snapshots else starting


def _baseline_losses(turn_id: str, actual: Trace, reference: Trace) -> list[dict]:
    losses = []
    empty = frozenset()
    actual_before = _at(actual.before, len(actual.before), empty)
    reference_before = _at(reference.before, len(reference.before), empty)
    stages = (
        ("before", actual.before, reference.before, empty, empty),
        ("after", actual.after, reference.after, actual_before, reference_before),
    )
    common = {"id": turn_id, "sources": ["baseline"]}
    for phase, snapshots, reference_snapshots, start, reference_start in stages:
        if phase == "after" and actual.called:
            # The last pre-call publication is held while the inference call runs.
            losses.extend(_losses(reference_before, actual_before, **common, phase="during"))
        for index in range(max(len(snapshots), len(reference_snapshots))):
            losses.extend(
                _losses(
                    _at(reference_snapshots, index, reference_start),
                    _at(snapshots, index, start),
                    **common,
                    phase=phase,
                    snapshot=index + 1,
                )
            )
    losses.extend(_losses(reference.memory, actual.memory, **common, phase="memory"))
    return losses


def _snapshot_losses(turn_id: str, trace: Trace) -> list[dict]:
    losses = []
    previous = frozenset()
    common = {"id": turn_id, "sources": ["previous_snapshot"]}
    for phase, snapshots in (("before", trace.before), ("after", trace.after)):
        for index, current in enumerate(snapshots, 1):
            losses.extend(_losses(previous, current, **common, phase=phase, snapshot=index))
            previous = current
    losses.extend(_losses(previous, trace.memory, **common, phase="memory"))
    return losses


def _previous_turn_losses(turn_id: str, actual: Trace, previous: PriorTurn) -> list[dict]:
    losses = _losses(
        previous.memory,
        actual.memory,
        id=turn_id,
        previous_id=previous.turn_id,
        phase="memory",
        sources=["previous_turn_memory"],
    )
    publication = previous.publication
    if publication is None:
        return losses

    visible = {
        "id": turn_id,
        "previous_id": publication.turn_id,
        "sources": ["previous_turn_visible"],
    }
    if actual.before:
        losses.extend(
            _losses(publication.alarms, actual.before[0], phase="before", snapshot=1, **visible)
        )
    else:
        losses.extend(_losses(publication.alarms, frozenset(), phase="before", **visible))
    if actual.called:
        at_call = actual.before[-1] if actual.before else frozenset()
        losses.extend(_losses(publication.alarms, at_call, phase="during", **visible))
    if actual.after:
        losses.extend(
            _losses(publication.alarms, actual.after[0], phase="after", snapshot=1, **visible)
        )
    return losses


def _regressions(
    turn_id: str, actual: Trace, reference: Trace | None, previous: PriorTurn | None
) -> list[dict]:
    rows = _baseline_losses(turn_id, actual, reference) if reference is not None else []
    rows.extend(_snapshot_losses(turn_id, actual))
    if previous is not None:
        rows.extend(_previous_turn_losses(turn_id, actual, previous))
    order = {"before": 0, "during": 1, "after": 2, "memory": 3}
    return sorted(rows, key=lambda row: (order[row["phase"]], row.get("snapshot", 0)))


class Emission(NamedTuple):
    turn: int
    phase: str


@dataclass
class Delays:
    expected_alerts: dict[tuple[str, Alarm], int] = field(default_factory=dict)
    observed_alerts: dict[tuple[str, Alarm], Emission] = field(default_factory=dict)
    expected_help: dict[str, int] = field(default_factory=dict)
    observed_help: dict[str, int] = field(default_factory=dict)

    def add(
        self,
        episode: str,
        turn: int,
        expected: Alarms,
        trace: Trace,
        *,
        wants_help: bool,
        saw_help: bool,
    ) -> None:
        for alarm in _ordered(expected):
            self.expected_alerts.setdefault((episode, alarm), turn)
        for phase, snapshots in (("before", trace.before), ("after", trace.after)):
            for alarm in frozenset().union(*snapshots):
                self.observed_alerts.setdefault((episode, alarm), Emission(turn, phase))
        if wants_help:
            self.expected_help.setdefault(episode, turn)
        if saw_help:
            self.observed_help.setdefault(episode, turn)

    def report(self) -> dict:
        alerts = []
        for (episode, alarm), expected in self.expected_alerts.items():
            emission = self.observed_alerts.get((episode, alarm))
            observed = emission.turn if emission else None
            alerts.append(
                {
                    "episode": episode,
                    "alarm": asdict(alarm),
                    **_delay(expected, observed),
                    "phase": emission.phase if emission else None,
                }
            )
        help_delays = [
            {"episode": episode, **_delay(expected, self.observed_help.get(episode))}
            for episode, expected in self.expected_help.items()
        ]
        return {"alerts": alerts, "help": help_delays}


def _delay(expected: int, observed: int | None) -> dict:
    return {
        "expected_turn": expected,
        "observed_turn": observed,
        "delay_turns": observed - expected if observed is not None else None,
    }


def score_alerts(gold: dict, predictions: dict, baseline: dict | None = None) -> dict:
    """Compare aligned turns. Delay is a signed turn difference from the first gold occurrence."""
    if gold.keys() != predictions.keys() or (
        baseline is not None and gold.keys() != baseline.keys()
    ):
        raise ValueError("Gold, predictions and baseline must use the same turn IDs")

    scores = {phase: Scores() for phase in ("visible", "memory", "before")}
    delays = Delays()
    help_counts = {"tp": 0, "fp": 0, "fn": 0}
    actions_correct = 0
    cases = {}
    regressions = []
    previous_by_episode: dict[str, PriorTurn] = {}
    for turn_id, target in gold.items():
        episode, _, turn_text = turn_id.rpartition(".")
        previous = previous_by_episode.get(episode)
        turn = previous.number + 1 if previous is not None else 1
        if not episode or turn_text != str(turn):
            raise ValueError(f"Unexpected turn order for {turn_id!r}")

        expected = _alarms(target["alarmas"])
        row = predictions[turn_id]
        trace = Trace.from_row(row)
        before = frozenset().union(*trace.before)
        visible = before.union(*trace.after)
        differences = {}
        for phase, observed in (("visible", visible), ("memory", trace.memory), ("before", before)):
            if mismatch := scores[phase].add(expected, observed):
                differences[phase] = mismatch

        actions = target["acciones"]
        action = row["action"]
        if action in actions:
            actions_correct += 1
        else:
            differences["action"] = {"expected": actions, "observed": action}
        wants_help, saw_help = "ayuda" in actions, action == "ayuda"
        help_counts["tp"] += wants_help and saw_help
        help_counts["fp"] += not wants_help and saw_help
        help_counts["fn"] += wants_help and not saw_help
        if wants_help != saw_help:
            differences["help"] = "fn" if wants_help else "fp"
        delays.add(episode, turn, expected, trace, wants_help=wants_help, saw_help=saw_help)

        reference = Trace.from_row(baseline[turn_id]) if baseline is not None else None
        losses = _regressions(turn_id, trace, reference, previous)
        if losses:
            differences["regressions"] = len(losses)
            regressions.extend(losses)
        if differences:
            cases[turn_id] = differences
        publication = previous.publication if previous is not None else None
        if snapshots := trace.after or trace.before:
            publication = Publication(turn_id, snapshots[-1])
        previous_by_episode[episode] = PriorTurn(turn_id, turn, trace.memory, publication)

    return {
        **{phase: accumulator.report() for phase, accumulator in scores.items()},
        "actions_correct": actions_correct,
        "turns": len(gold),
        "help": help_counts,
        "regressions": regressions,
        "delays": delays.report(),
        "cases": cases,
    }
