import unittest

from tools.quality.rust_boundaries import API, BRIDGE, CORE, ROOT, STORE, violations


def package(name: str, *dependencies: str) -> dict:
    return {
        "name": name,
        "manifest_path": f"crates/{name}/Cargo.toml",
        "dependencies": [{"name": target, "kind": None} for target in dependencies],
    }


def workspace() -> dict[str, dict]:
    return {
        CORE: package(CORE, "serde"),
        STORE: package(STORE, CORE, "pulsys-seed", "rusqlite"),
        API: package(API, CORE, STORE),
        BRIDGE: package(BRIDGE, API, "flutter_rust_bridge"),
    }


class RustBoundariesTest(unittest.TestCase):
    def test_api_can_add_an_engine_and_use_sqlite_in_fixtures(self) -> None:
        crates = workspace()
        crates["pulsys-voice"] = package("pulsys-voice")
        crates[API]["dependencies"].extend(
            [
                {"name": "pulsys-voice", "kind": None},
                {"name": "rusqlite", "kind": "dev"},
            ]
        )
        self.assertEqual(violations(list(crates.values())), [])

    def test_layer_violations_name_the_original_package_even_when_renamed(self) -> None:
        for owner, forbidden in {
            CORE: [STORE, API, BRIDGE, "pulsys-sync", "rusqlite", "ureq"],
            STORE: [API, BRIDGE],
            BRIDGE: [STORE, CORE, "rusqlite"],
            API: [BRIDGE, "rusqlite", "flutter_rust_bridge"],
        }.items():
            for target in forbidden:
                with self.subTest(owner=owner, dependency=target):
                    crates = workspace()
                    crates[owner]["dependencies"].append(
                        {
                            "name": target,
                            "rename": "alias",
                            "kind": None,
                            "optional": True,
                        }
                    )
                    (error,) = violations(list(crates.values()))
                    self.assertIn(f"{owner} -> {target}", error)

        with self.subTest(owner=API, dependency=BRIDGE, kind="dev"):
            crates = workspace()
            crates[API]["dependencies"].append({"name": BRIDGE, "kind": "dev"})
            (error,) = violations(list(crates.values()))
            self.assertIn(f"{API} -> {BRIDGE}", error)

    def test_tauri_cannot_return_via_build_tests_or_local_paths(self) -> None:
        for dependency in (
            {"name": "tauri", "kind": "dev"},
            {"name": "tauri-build", "kind": "build"},
            {"name": "pulsys", "kind": None, "path": str(ROOT / "src-tauri")},
        ):
            with self.subTest(dependency=dependency):
                crates = workspace()
                crates[API]["dependencies"].append(dependency)
                (error,) = violations(list(crates.values()))
                self.assertIn("Tauri", error)

    def test_missing_core_cannot_silently_disable_domain_checks(self) -> None:
        crates = workspace()
        del crates[CORE]
        (error,) = violations(list(crates.values()))
        self.assertIn(CORE, error)
