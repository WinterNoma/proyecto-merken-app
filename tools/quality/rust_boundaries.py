import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LEGACY_HOST = (ROOT / "src-tauri", ROOT / "plugins", ROOT / "crates/local-speech")
CORE, STORE, API, BRIDGE = "pulsys-core", "pulsys-store", "pulsys-api", "pulsys-bridge"
REQUIRED = {CORE, STORE, API, BRIDGE}


def legacy_path(path: str | None) -> bool:
    return bool(path) and any(Path(path).is_relative_to(base) for base in LEGACY_HOST)


def dependency_error(owner: str, dependency: dict, workspace: set[str]) -> str | None:
    name = dependency["name"]
    if (
        name == "tauri"
        or name.startswith("tauri-")
        or legacy_path(dependency.get("path"))
    ):
        return "Keep Tauri and its plugins outside the Flutter workspace."
    if owner == CORE and (
        name in workspace
        or name.startswith("pulsys-")
        or name in {"rusqlite", "flutter_rust_bridge", "ureq", "reqwest"}
    ):
        return "Keep the domain independent of application layers and I/O."
    if owner == STORE and name in {API, BRIDGE}:
        return "Call the store from the API and keep transport out of storage."
    if owner == API and name == BRIDGE:
        return "Keep pulsys-api independent of its FFI consumer, including in tests."
    if owner == BRIDGE and (
        name == "rusqlite"
        or (name != API and (name in workspace or name.startswith("pulsys-")))
    ):
        return "Expose product operations through pulsys-api."
    if owner == API and name == "rusqlite" and dependency["kind"] != "dev":
        return "Use pulsys-store for SQLite outside API tests."
    if owner != BRIDGE and name == "flutter_rust_bridge":
        return "Keep Flutter FFI in pulsys-bridge."
    return None


def violations(packages: list[dict]) -> list[str]:
    workspace = {package["name"] for package in packages}
    errors = [
        f"Cargo.toml: missing required workspace member {name}"
        for name in sorted(REQUIRED - workspace)
    ]
    for package in packages:
        owner = package["name"]
        manifest = package["manifest_path"]
        if legacy_path(manifest):
            errors.append(f"{manifest}: remove the legacy host from the workspace.")
        for dependency in package["dependencies"]:
            reason = dependency_error(owner, dependency, workspace)
            if reason:
                errors.append(f"{manifest}: {owner} -> {dependency['name']}. {reason}")
    return errors


def main() -> int:
    try:
        result = subprocess.run(
            [
                "cargo",
                "metadata",
                "--offline",
                "--locked",
                "--no-deps",
                "--format-version",
                "1",
            ],
            cwd=ROOT,
            stdout=subprocess.PIPE,
            check=True,
        )
        packages = json.loads(result.stdout)["packages"]
        errors = violations(packages)
    except (
        OSError,
        subprocess.CalledProcessError,
        ValueError,
        KeyError,
        TypeError,
    ) as error:
        print(f"Could not inspect Cargo metadata: {error}", file=sys.stderr)
        return 2
    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    print(
        f"Rust boundaries OK ({len(packages)} workspace packages, direct dependencies)."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
