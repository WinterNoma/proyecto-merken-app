"""Run the local Pulsys quality checks from any working directory."""

import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "app"
PYTHON = sys.executable
RUST = os.environ.get("RUSTUP_TOOLCHAIN", "1.96.0")


def flutter_bin() -> Path:
    if root := os.environ.get("FLUTTER_ROOT"):
        return Path(root) / "bin"
    if executable := shutil.which("flutter"):
        return Path(executable).parent
    properties = APP / "android/local.properties"
    if properties.exists():
        for line in properties.read_text(encoding="utf-8").splitlines():
            if line.startswith("flutter.sdk="):
                return Path(line.split("=", 1)[1].replace("\\\\", "\\")) / "bin"
    raise FileNotFoundError("Define FLUTTER_ROOT o añade Flutter al PATH.")


def run(cwd: Path, *command: str) -> None:
    print(f"\n[{cwd.relative_to(ROOT)}] {subprocess.list2cmdline(command)}", flush=True)
    subprocess.run(command, cwd=cwd, check=True)


def check_tools() -> None:
    run(ROOT, "ruff", "format", "--no-cache", "--check", "tools/quality")
    run(ROOT, "ruff", "check", "--no-cache", "tools/quality")
    run(ROOT, PYTHON, "-B", "-m", "unittest", "discover", "-s", "tools/quality")
    run(ROOT, PYTHON, "-B", "tools/quality/rust_boundaries.py")


def check_rust(quick: bool) -> None:
    pilot = ("-p", "pulsys-api", "-p", "pulsys-bridge")
    run(ROOT, "cargo", "fmt", *pilot, "--", "--check")
    scope = pilot if quick else ("--workspace",)
    run(
        ROOT,
        "cargo",
        "clippy",
        *scope,
        "--all-targets",
        "--locked",
        "--",
        "-D",
        "warnings",
    )
    run(ROOT, "cargo", "test", *scope, "--locked", "--quiet")


def check_flutter(base: str, quick: bool) -> None:
    sdk = flutter_bin()
    dart = sdk / "cache/dart-sdk/bin" / ("dart.exe" if os.name == "nt" else "dart")
    flutter = sdk / ("flutter.bat" if os.name == "nt" else "flutter")
    if not (APP / ".dart_tool/package_config.json").exists():
        raise FileNotFoundError("Ejecuta flutter pub get --offline desde app/.")
    run(APP, str(dart), "format", "--output=none", "--set-exit-if-changed", ".")
    run(APP, str(dart), "analyze", "--fatal-infos")
    run(APP, str(dart), "tool/quality.dart", base)
    targets = ("test/quality", "test/config") if quick else ()
    run(
        APP,
        str(flutter),
        "--no-version-check",
        "test",
        "--no-pub",
        "--reporter",
        "expanded",
        *targets,
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--base", default="HEAD", help="Local Git revision for Dart limits"
    )
    parser.add_argument(
        "--quick", action="store_true", help="Pilot Rust and Flutter quality tests only"
    )
    args = parser.parse_args()
    os.environ.update(
        CARGO_NET_OFFLINE="true",
        RUSTUP_TOOLCHAIN=RUST,
        FLUTTER_SUPPRESS_ANALYTICS="true",
        DART_SUPPRESS_ANALYTICS="true",
    )
    try:
        check_tools()
        check_rust(args.quick)
        check_flutter(args.base, args.quick)
    except subprocess.CalledProcessError as error:
        print(f"FALLÓ ({error.returncode}) {error.cmd}", file=sys.stderr)
        return 1
    except OSError as error:
        print(f"NO EJECUTADO · {error}", file=sys.stderr)
        return 2
    scope = "rápido" if args.quick else "completo"
    print(f"PASÓ · control local {scope}. Formato Rust limitado a api y bridge.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
