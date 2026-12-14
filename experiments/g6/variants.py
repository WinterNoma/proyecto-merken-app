"""Derive bounded Android experiments, without touching the frozen desktop runner."""

import argparse
import json
from dataclasses import asdict, dataclass
from pathlib import Path

from .bank import ROOT, verify_files


@dataclass(frozen=True)
class Variant:
    threads: int
    context: int


VARIANTS = {
    "single": Variant(1, 4096),
    "compact": Variant(1, 2048),
    "dual": Variant(2, 2048),
}


def _change(source: str, before: str, after: str) -> str:
    if source.count(before) != 1:
        raise ValueError(f"runner changed: {before}")
    return source.replace(before, after)


def _configure(source: str, config: Variant) -> str:
    source = _change(source, "const THREADS: i32 = 4;", f"const THREADS: i32 = {config.threads};")
    return _change(
        source,
        "const CONTEXT_TOKENS: u32 = 4096;",
        f"const CONTEXT_TOKENS: u32 = {config.context};",
    )


def _manifest(source: str, name: str) -> str:
    crates = ROOT.parents[1] / "crates"
    for package in ("core", "slm"):
        path = json.dumps((crates / package).as_posix(), ensure_ascii=False)
        source = _change(source, f'"../../../crates/{package}"', path)
    return _change(
        source, "[workspace]", f'[[bin]]\nname = "g6-{name}"\npath = "src/main.rs"\n\n[workspace]'
    )


def materialize(parent: Path, name: str) -> Path:
    config = VARIANTS[name]
    if parent.resolve().is_relative_to(ROOT.parents[1]):
        raise ValueError("keep generated copies outside the checkout")
    digest = verify_files(ROOT / "acquisition.sha256.json", ROOT)
    source = ROOT / "runner"
    destination = parent / name
    destination.mkdir(parents=True, exist_ok=False)
    (destination / "src").mkdir()
    for data in ("Cargo.lock", "contract.gbnf"):
        (destination / data).write_bytes((source / data).read_bytes())
    rust_files = ("main", "sampling", "protocol", "generation", "model", "vitals")
    for module in rust_files:
        path = Path("src") / f"{module}.rs"
        code = (source / path).read_text(encoding="utf-8")
        if module == "generation":
            code = _configure(code, config)
        (destination / path).write_text(code, encoding="utf-8", newline="\n")
    manifest = _manifest((source / "Cargo.toml").read_text(encoding="utf-8"), name)
    (destination / "Cargo.toml").write_text(manifest, encoding="utf-8", newline="\n")
    metadata = {"base": digest, "binary": f"g6-{name}", **asdict(config)}
    (destination / "variant.json").write_text(
        json.dumps(metadata, indent=2) + "\n", encoding="utf-8", newline="\n"
    )
    return destination


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("variants", nargs="+", choices=VARIANTS)
    args = parser.parse_args()
    for name in args.variants:
        print(materialize(args.out, name))
