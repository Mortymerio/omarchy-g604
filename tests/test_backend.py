#!/usr/bin/env python3
"""Comprehensive unit and CLI tests for bin/g604-ctl."""

from __future__ import annotations

import importlib.machinery
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

PLUGIN_DIR = Path(__file__).resolve().parent.parent
CTL_PATH = PLUGIN_DIR / "bin" / "g604-ctl"


def load_ctl_module():
    loader = importlib.machinery.SourceFileLoader("g604_ctl", str(CTL_PATH))
    spec = importlib.util.spec_from_loader("g604_ctl", loader)
    assert spec is not None
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod


class TestG604Backend(unittest.TestCase):
    def setUp(self) -> None:
        self.tmpdir = tempfile.TemporaryDirectory()
        self.cfg_dir = Path(self.tmpdir.name) / "cfg"
        self.mock_file = Path(self.tmpdir.name) / "mock_state.json"
        self.env = os.environ.copy()
        self.env["G604_CONFIG_DIR"] = str(self.cfg_dir)
        self.env["G604_MOCK_FILE"] = str(self.mock_file)

    def tearDown(self) -> None:
        self.tmpdir.cleanup()

    def run_cli(self, *args: str, use_mock: bool = True) -> dict:
        env = self.env.copy()
        if not use_mock:
            env.pop("G604_MOCK_FILE", None)
        proc = subprocess.run(
            [sys.executable, str(CTL_PATH), *args],
            env=env,
            capture_output=True,
            text=True,
            check=True,
        )
        return json.loads(proc.stdout)

    def test_status_mock_initial(self) -> None:
        data = self.run_cli("status")
        self.assertTrue(data["connected"])
        self.assertEqual(data["device"]["name"], "Logitech G604")
        self.assertTrue(data["device"]["isG604"])
        self.assertEqual(len(data["profiles"]), 5)
        self.assertEqual(len(data["profiles"][0]["resolutions"]), 5)
        self.assertEqual(len(data["profiles"][0]["buttons"]), 15)
        self.assertEqual(data["profiles"][0]["buttons"][3]["label"], "G4")
        self.assertEqual(data["profiles"][0]["buttons"][8]["label"], "G9")

    def test_profile_operations(self) -> None:
        data = self.run_cli("profile", "active", "2")
        self.assertEqual(data["activeProfile"], 2)
        self.assertTrue(data["profiles"][2]["active"])
        self.assertFalse(data["profiles"][0]["active"])

        data = self.run_cli("profile", "enable", "3", "on")
        self.assertTrue(data["profiles"][3]["enabled"])

        data = self.run_cli("profile", "name", "2", "Coding <img src=x>")
        self.assertNotIn("<", data["profiles"][2]["name"])
        self.assertNotIn(">", data["profiles"][2]["name"])
        self.assertEqual(data["profiles"][2]["name"], "Coding img srcx")

    def test_dpi_and_report_rate(self) -> None:
        data = self.run_cli("dpi", "set", "0", "2", "1830")
        self.assertEqual(data["profiles"][0]["resolutions"][2]["dpi"], 1850)

        data = self.run_cli("dpi", "active", "0", "4")
        self.assertTrue(data["profiles"][0]["resolutions"][4]["active"])
        self.assertFalse(data["profiles"][0]["resolutions"][2]["active"])

        data = self.run_cli("dpi", "default", "0", "1")
        self.assertTrue(data["profiles"][0]["resolutions"][1]["default"])

        data = self.run_cli("dpi", "disable", "0", "4", "on")
        self.assertTrue(data["profiles"][0]["resolutions"][4]["disabled"])

        data = self.run_cli("rate", "set", "0", "500")
        self.assertEqual(data["profiles"][0]["reportRate"], 500)

    def test_button_remapping_all_types(self) -> None:
        data = self.run_cli("button", "set", "0", "3", "button", "5")
        self.assertEqual(data["profiles"][0]["buttons"][3]["actionType"], "button")
        self.assertEqual(data["profiles"][0]["buttons"][3]["button"], 5)

        data = self.run_cli("button", "set", "0", "4", "key", "KEY_F13")
        self.assertEqual(data["profiles"][0]["buttons"][4]["actionType"], "key")
        self.assertEqual(data["profiles"][0]["buttons"][4]["key"], "KEY_F13")
        self.assertEqual(data["profiles"][0]["buttons"][4]["keyCode"], 183)

        data = self.run_cli("button", "set", "0", "5", "special", "profile-cycle-up")
        self.assertEqual(data["profiles"][0]["buttons"][5]["actionType"], "special")
        self.assertEqual(data["profiles"][0]["buttons"][5]["special"], "profile-cycle-up")

        steps = [
            {"type": "press", "key": "KEY_LEFTCTRL"},
            {"type": "press", "key": "KEY_LEFTSHIFT"},
            {"type": "press", "key": "KEY_T"},
            {"type": "wait", "ms": 25},
            {"type": "release", "key": "KEY_T"},
            {"type": "release", "key": "KEY_LEFTSHIFT"},
            {"type": "release", "key": "KEY_LEFTCTRL"},
        ]
        data = self.run_cli("button", "set", "0", "6", "macro", json.dumps(steps))
        self.assertEqual(data["profiles"][0]["buttons"][6]["actionType"], "macro")
        self.assertEqual(len(data["profiles"][0]["buttons"][6]["macro"]), 7)
        self.assertEqual(data["profiles"][0]["buttons"][6]["macro"][3]["ms"], 25)

        data = self.run_cli("button", "set", "0", "7", "none")
        self.assertEqual(data["profiles"][0]["buttons"][7]["actionType"], "none")

    def test_presets_and_macros_library(self) -> None:
        self.run_cli("dpi", "set", "0", "0", "1250")
        self.run_cli("rate", "set", "0", "250")
        data = self.run_cli("preset", "save", "Work Setup", "0")
        self.assertEqual(len(data["presets"]), 1)
        self.assertEqual(data["presets"][0]["id"], "work_setup")

        data = self.run_cli("preset", "load", "work_setup", "1")
        self.assertEqual(data["profiles"][1]["resolutions"][0]["dpi"], 1250)
        self.assertEqual(data["profiles"][1]["reportRate"], 250)

        data = self.run_cli("preset", "delete", "work_setup")
        self.assertEqual(len(data["presets"]), 0)

        steps = [
            {"type": "press", "key": "KEY_A"},
            {"type": "wait", "ms": 30},
            {"type": "release", "key": "KEY_A"},
        ]
        data = self.run_cli("macro", "save", "Quick A", json.dumps(steps))
        ids = [m["id"] for m in data["savedMacros"]]
        self.assertIn("quick_a", ids)

        data = self.run_cli("macro", "delete", "quick_a")
        ids = [m["id"] for m in data["savedMacros"]]
        self.assertNotIn("quick_a", ids)

    def test_invalid_macro_rejected(self) -> None:
        data = self.run_cli("button", "set", "0", "3", "macro", "[]")
        self.assertFalse(data["connected"])
        self.assertEqual(data["error"], "error")

    def test_live_sysfs_battery_and_tuple_roundtrip(self) -> None:
        mod = load_ctl_module()
        batt = mod.read_hidpp_battery("G604")
        self.assertIn("level", batt)
        self.assertIn("status", batt)
        steps = mod.parse_macro_steps([
            {"type": "press", "key": "KEY_LEFTCTRL"},
            {"type": "wait", "ms": 15},
            {"type": "release", "key": "KEY_LEFTCTRL"},
        ])
        tuples = mod.macro_steps_to_tuples(steps)
        self.assertEqual(tuples, [(1, 29), (3, 15), (2, 29)])
        self.assertEqual(mod.tuples_to_macro_steps(tuples), steps)

    def test_invalid_preset_rejected_atomically(self) -> None:
        mod = load_ctl_module()
        before = self.run_cli("status")
        orig_profile = before["profiles"][1]

        presets_dir = self.cfg_dir / "presets"
        presets_dir.mkdir(parents=True, exist_ok=True)

        invalid_cases = [
            # Negative resolution index must not wrap around to last element
            {
                "id": "neg_res",
                "name": "Neg Res",
                "reportRate": 125,
                "resolutions": [{"index": -1, "dpi": 1600, "disabled": False, "active": True}],
                "buttons": [],
            },
            # Negative button index must not wrap around to last button
            {
                "id": "neg_btn",
                "name": "Neg Btn",
                "reportRate": 125,
                "resolutions": [],
                "buttons": [{"index": -1, "actionType": "none"}],
            },
            # Unknown actionType must not fall through to disabling button, and earlier valid
            # changes (reportRate + valid button 0) must not be partially applied
            {
                "id": "bad_action",
                "name": "Bad Action",
                "reportRate": 125,
                "resolutions": [{"index": 0, "dpi": 1600, "disabled": False, "active": True}],
                "buttons": [
                    {"index": 3, "actionType": "key", "key": "KEY_F13"},
                    {"index": 4, "actionType": "explode_mouse"},
                ],
            },
            # Out-of-range index must be rejected
            {
                "id": "oob_btn",
                "name": "OOB Btn",
                "reportRate": 125,
                "resolutions": [],
                "buttons": [{"index": 99, "actionType": "none"}],
            },
            # Active + disabled resolution must be rejected
            {
                "id": "active_disabled",
                "name": "Active Disabled",
                "reportRate": 125,
                "resolutions": [{"index": 0, "dpi": 800, "disabled": True, "active": True}],
                "buttons": [],
            },
        ]

        for case in invalid_cases:
            (presets_dir / f"{case['id']}.json").write_text(json.dumps(case), encoding="utf-8")
            res = self.run_cli("preset", "load", case["id"], "1")
            self.assertFalse(res["connected"], f"Case {case['id']} should fail")
            self.assertEqual(res["error"], "error", f"Case {case['id']} should return error")
            after = self.run_cli("status")
            self.assertEqual(
                after["profiles"][1],
                orig_profile,
                f"Case {case['id']} must leave target profile completely unchanged",
            )

        # Direct validator sanity check on valid preset
        valid = mod.validate_and_normalize_preset(
            {
                "reportRate": 500,
                "resolutions": [{"index": 0, "dpi": 1600, "disabled": False, "active": True}],
                "buttons": [{"index": 3, "actionType": "key", "key": "KEY_F13"}],
            },
            num_resolutions=5,
            num_buttons=15,
            valid_report_rates=[125, 250, 500, 1000],
            resolution_bounds={0: (100, 25500)},
        )
        self.assertEqual(valid["reportRate"], 500)
        self.assertEqual(valid["buttons"][0]["value"], "KEY_F13")

    def test_installer_script_avoids_command_string_interpolation(self) -> None:
        installer = (Path(__file__).resolve().parents[1] / "contrib" / "install-ratbagd-resync.sh").read_text(
            encoding="utf-8"
        )
        # Must not interpolate SERVICE_SRC or UDEV_SRC into an INSTALL_CMD string
        self.assertNotIn("INSTALL_CMD=", installer)
        # Must pass paths as separate positional arguments to /bin/sh -eu -c '...' _ "$SERVICE_SRC" "$UDEV_SRC"
        self.assertIn('_ "${SERVICE_SRC}" "${UDEV_SRC}"', installer)
        # Must check destination ownership (0:0) and reject symlinks before replacing
        self.assertIn('stat -c "%u:%g"', installer)
        self.assertIn('[ -L "$dst" ]', installer)

    def test_ratbag_backend_rollback_semantics(self) -> None:
        mod = load_ctl_module()

        class FakeGLib:
            @staticmethod
            def Variant(sig: str, val):
                return (sig, val)

        class FakeRatbagBackend(mod.RatbagBackend):
            def __init__(self, fail_on_write=None, fail_on_restore=None, fail_commit_count=0):
                self.GLib = FakeGLib
                self.fail_on_write = fail_on_write or set()
                self.fail_on_restore = fail_on_restore or set()
                self.fail_commit_count = fail_commit_count
                self.in_rollback = False
                self.ops: list[tuple[str, str, str]] = []
                self.commit_calls = 0

            def _find_device_path(self):
                return "/dev/0"

            def _get_profile_path(self, dev_path, profile_idx):
                return "/dev/0/p0"

            def _get_all_props(self, path, iface):
                if iface == self.IFACE_PROFILE:
                    return {
                        "ReportRate": 500,
                        "ReportRates": [125, 250, 500, 1000],
                        "Resolutions": ["/dev/0/p0/r0"],
                        "Buttons": ["/dev/0/p0/b0", "/dev/0/p0/b1"],
                    }
                if iface == self.IFACE_RESOLUTION:
                    return {
                        "Resolution": (800, 800),
                        "Resolutions": [100, 800, 1600, 25500],
                        "IsDisabled": False,
                        "IsActive": True,
                    }
                return {}

            def _get_prop(self, path, iface, prop):
                if iface == self.IFACE_BUTTON and prop == "Mapping":
                    return (mod.ACTION_BUTTON, 1 if path.endswith("b0") else 2)
                return None

            def _set_prop(self, path, iface, prop, val):
                key = f"{path}:{prop}"
                self.ops.append(("set", key, str(val)))
                if not self.in_rollback and key in self.fail_on_write:
                    self.in_rollback = True
                    raise RuntimeError(f"write boom on {key}")
                if self.in_rollback and key in self.fail_on_restore:
                    raise RuntimeError(f"restore boom on {key}")

            def _call(self, path, iface, method, *args):
                key = f"{path}:{method}"
                self.ops.append(("call", key, ""))
                if not self.in_rollback and key in self.fail_on_write:
                    self.in_rollback = True
                    raise RuntimeError(f"call boom on {key}")
                if self.in_rollback and key in self.fail_on_restore:
                    raise RuntimeError(f"restore boom on {key}")

            def _commit(self, dev_path):
                self.commit_calls += 1
                self.ops.append(("commit", dev_path, ""))
                if self.fail_commit_count > 0:
                    self.fail_commit_count -= 1
                    self.in_rollback = True
                    raise RuntimeError("commit timeout")

        preset = {
            "reportRate": 1000,
            "resolutions": [{"index": 0, "dpi": 1600, "disabled": False, "active": True}],
            "buttons": [
                {"index": 0, "actionType": "key", "key": "KEY_A"},
                {"index": 1, "actionType": "key", "key": "KEY_B"},
            ],
        }

        # 1. Ambiguous failure on the very FIRST write must still trigger rollback and report verified restoration
        b1 = FakeRatbagBackend(fail_on_write={"/dev/0/p0:ReportRate"})
        with self.assertRaises(RuntimeError) as ctx1:
            b1.apply_preset(0, preset)
        self.assertIn("verified restored", str(ctx1.exception))
        # Must have attempted restoring reportRate, resolution, and both buttons
        restore_keys = [k for _, k, _ in b1.ops[1:]]
        self.assertIn("/dev/0/p0:ReportRate", restore_keys)
        self.assertIn("/dev/0/p0/b0:Mapping", restore_keys)
        self.assertIn("/dev/0/p0/b1:Mapping", restore_keys)

        # 2. Failure during rollback must NOT stop remaining restores and must report incomplete restoration
        b2 = FakeRatbagBackend(
            fail_on_write={"/dev/0/p0/b1:Mapping"},
            fail_on_restore={"/dev/0/p0/b0:Mapping"},
        )
        with self.assertRaises(RuntimeError) as ctx2:
            b2.apply_preset(0, preset)
        msg2 = str(ctx2.exception)
        self.assertIn("restoration incomplete", msg2)
        self.assertNotIn("verified restored", msg2)
        self.assertIn("button[0]", msg2)
        # button[1] restore must still have been attempted after button[0] failed
        self.assertGreaterEqual(sum(1 for _, k, _ in b2.ops if k == "/dev/0/p0/b1:Mapping"), 2)

        # 3. Ambiguous commit failure must attempt rollback + re-commit; if re-commit fails, report incomplete
        b3 = FakeRatbagBackend(fail_commit_count=2)
        with self.assertRaises(RuntimeError) as ctx3:
            b3.apply_preset(0, preset)
        self.assertEqual(b3.commit_calls, 2)
        self.assertIn("restoration incomplete", str(ctx3.exception))
        self.assertIn("commit:", str(ctx3.exception))


if __name__ == "__main__":
    unittest.main(verbosity=2)
