"""Frozen, label-free requests for the supplementary Spanish experiments."""

from collections.abc import Iterable
from pathlib import Path
from unicodedata import normalize

from experiments.g6 import bank
from experiments.g6_hf import capture as reference

from . import chats, nuextract, scope

ROOT = Path(__file__).resolve().parent
ORIGINALS = tuple(name for name in bank.models() if name not in reference.CANDIDATES)
DECISIONS = ("tde", "uno", "vela", "laya-task", "laya-gguf", "rho")
CHAT = ("qwen35", "lfm25", "oskaron", "lfm3", "aion", "bolt")
TEMPLATES = ("nuextract-tiny", "nuextract2")
GENERATIVE = (*ORIGINALS, *CHAT, *TEMPLATES)
CLASSIFIERS = (*DECISIONS, "gliner", "scope")
NAMES = (*GENERATIVE, *CLASSIFIERS)
INPUTS = "7295943d4a8cca41d36de948b719ef745f860b60304e43b92eeeb796ce5b952f"
TERMS = "ec00b802a1dae25e75a389d366539ac5a34c3d7b1533cd8e22e887c963f9e7ee"
BASE = "b28db2f40b26d47f7af0df4bda9ac2065b93a8eed6793140017eb6accdbf811f"

QUESTIONS = (
    "¿La persona pide continuar la entrevista o recibir otra pregunta?",
    "¿La persona pide solo registrar lo dicho sin continuar la entrevista?",
    "¿La persona pide recibir el resumen actual?",
    "¿La persona pide consultar la ficha o saber qué se puede registrar sobre la cefalea?",
    "¿La persona pide consultar una lectura de su pulso?",
    "¿La persona hace una petición distinta de continuar, solo registrar, recibir el resumen, "
    "consultar la ficha o consultar el pulso?",
)


def verify_manifest(manifest: Path, expected: str, *, base: Path | None = None) -> str:
    if bank.file_digest(manifest) != expected:
        raise ValueError(f"unexpected frozen manifest: {manifest.name}")
    verified = bank.verify_files(manifest, manifest.parent if base is None else base)
    if verified != expected:
        raise ValueError(f"manifest changed during verification: {manifest.name}")
    return verified


def module(name: str) -> str:
    if name not in CLASSIFIERS:
        raise ValueError("unknown classifier")
    return name.replace("-", "_")


def catalog() -> dict:
    records = bank.decode((ROOT / "catalog.json").read_text(encoding="utf-8"))
    if records.keys() != set(CHAT + TEMPLATES + CLASSIFIERS):
        raise ValueError("incomplete inventory")
    return records


def model_record(name: str) -> dict:
    if name in ORIGINALS:
        model = bank.models()[name]
        prefix = "G6" if model["root"] == "project" else "gguf"
        return {**model, "root": "exports", "path": f"{prefix}/{model['path']}"}
    if name not in CHAT + TEMPLATES:
        raise ValueError("not a supplementary GGUF")
    files = catalog()[name]["files"]
    [(path, data)] = [(k, f) for k, f in files.items() if k.endswith(".gguf")]
    return {**data, "root": "exports", "path": f"nuevos/{name}/{path}"}


def verified_folder(storage: Path, name: str) -> Path:
    if name not in CLASSIFIERS:
        raise ValueError("not a classifier")
    folder = (storage / "nuevos" / name).resolve()
    if not folder.is_relative_to(storage.resolve()):
        raise ValueError("invalid model folder")
    files = catalog()[name]["files"]
    present = {f.relative_to(folder).as_posix() for f in folder.rglob("*") if f.is_file()}
    if present != files.keys():
        raise ValueError("model folder differs from the inventory")
    for relative, data in files.items():
        path = (folder / relative).resolve()
        if (
            not path.is_relative_to(folder)
            or path.stat().st_size != data["bytes"]
            or bank.file_digest(path) != data["sha256"]
        ):
            raise ValueError(f"artifact mismatch: {relative}")
    return folder


def vocabulary(folder: Path) -> tuple[str, ...]:
    path = folder / "terminos.jsonl"
    if bank.file_digest(path) != TERMS:
        raise ValueError("vocabulary mismatch")
    return tuple(row["term"] for row in bank.read_lines(path))


def occurrences(text: str, terms: Iterable[str]) -> list[tuple[int, int, str]]:
    words = sorted(scope._word_spans(text))
    lexicon = {normalize("NFC", term).casefold(): term for term in terms}
    longest = max((len(t.split()) for t in lexicon), default=0)
    spans = []
    for i, (start, _) in enumerate(words):
        for _, end in words[i : i + longest]:
            candidate = normalize("NFC", text[start:end]).casefold()
            if candidate in lexicon:
                spans.append((start, end, lexicon[candidate]))
    return spans


def samples(name: str, folder: Path | None) -> list[dict]:
    if name not in NAMES:
        raise ValueError("unknown candidate")
    if name in DECISIONS:
        if folder is not None:
            raise ValueError("no external inputs for intent")
        verify_manifest(bank.BANK / "inputs.sha256.json", INPUTS)
        return [{"id": k, "text": v} for k, v in bank.turns("ACINS").items()]
    if folder is None:
        raise ValueError("contrast inputs are required")
    return reference.inputs(folder / reference.INPUTS)


def payloads(name: str, rows: list[dict], folder: Path | None) -> list[dict]:
    if name not in NAMES:
        raise ValueError("unknown candidate")
    if name in ORIGINALS:
        return list(reference.requests(rows, bank.models()[name]["template"]))
    terms = vocabulary(folder) if name == "scope" and folder else ()
    if name == "scope" and not terms:
        raise ValueError("missing terms")
    requests = []
    for pos, row in enumerate(rows, 1):
        text = row["text"]
        if name in GENERATIVE:
            render = nuextract.prompt if name in TEMPLATES else chats.prompt
            fields = {"prompt": render(name, text)}
        elif name in DECISIONS:
            fields = {"text": text, "questions": QUESTIONS}
        elif name == "scope":
            heads = dict(scope._word_spans(text))
            spans = [(i, heads[i]) for i, _, _ in occurrences(text, terms)]
            fields = {"text": text, "spans": spans}
        else:
            fields = {"text": text}
        requests.append({"id": f"P{pos:03}", **fields})
    return requests


def fingerprint(request: dict) -> str:
    data = request["prompt"] if "prompt" in request else bank.encoded(request)
    return bank.digest(data.encode("utf-8"))


def specification(name: str, engine: str) -> dict:
    if name not in NAMES:
        raise ValueError("unknown model")
    verify_manifest(bank.ROOT / "acquisition.sha256.json", BASE)
    sources = [ROOT / f for f in ("acquire.py", "protocol.py")]
    if name in CLASSIFIERS:
        adapter = "laya_native" if engine == "llama-systemone" else module(name)
        sources.append(ROOT / (adapter + ".py"))
    elif name in CHAT + TEMPLATES:
        sources.append(ROOT / ("chats.py" if name in CHAT else "nuextract.py"))
    if name not in DECISIONS:
        sources.append(Path(reference.__file__))
    record = model_record(name) if name in ORIGINALS else catalog()[name]
    return {
        "name": name,
        "protocol": "g6-annex-es-v1",
        "sources": {p.name: bank.file_digest(p) for p in sources},
        "base": BASE,
        "record_sha256": bank.digest(bank.encoded(record).encode()),
        "inputs": INPUTS if name in DECISIONS else reference.INPUT_SHA256,
        "terms": TERMS if name == "scope" else None,
        "questions": list(QUESTIONS) if name in DECISIONS else None,
        "threads": 4,
        "engine": engine,
    }
