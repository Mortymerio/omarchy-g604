#!/usr/bin/env python3
"""Static & regression tests for Omarchy plugin manifest, i18n, and UI safety."""

from __future__ import annotations

import json
import re
import unittest
from pathlib import Path

PLUGIN_DIR = Path(__file__).resolve().parent.parent


class TestOmarchyPluginSafetyAndQuality(unittest.TestCase):
    def test_manifest_contract(self) -> None:
        manifest = json.loads((PLUGIN_DIR / "manifest.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest["schemaVersion"], 1)
        self.assertRegex(manifest["id"], r"^[a-z0-9][a-z0-9._-]*$")
        self.assertFalse(manifest["id"].startswith("omarchy."))
        self.assertIn("bar-widget", manifest["kinds"])
        ep = manifest["entryPoints"]["barWidget"]
        self.assertTrue((PLUGIN_DIR / ep).is_file())

    def test_i18n_keys_match(self) -> None:
        en = json.loads((PLUGIN_DIR / "i18n" / "en.json").read_text(encoding="utf-8"))
        es = json.loads((PLUGIN_DIR / "i18n" / "es.json").read_text(encoding="utf-8"))
        self.assertEqual(set(en.keys()), set(es.keys()))

        # Verify every static strings.t(...) / strings.tn(...) key used in Panel.qml exists in en.json
        qml = (PLUGIN_DIR / "Panel.qml").read_text(encoding="utf-8")
        used = set(re.findall(r'strings\.tn?\(\s*"([a-zA-Z0-9_.-]+)"\s*[,)]', qml))
        for key in used:
            self.assertIn(key, en, f"Missing i18n key in en.json: {key}")
        for lvl in ("Full", "High", "Normal", "Low", "Critical"):
            self.assertIn(f"battery.level.{lvl}", en)

    def test_no_raw_autotext_in_qml(self) -> None:
        qml = (PLUGIN_DIR / "Panel.qml").read_text(encoding="utf-8")
        # Only the PlainText inline component definition should declare a raw `Text {`
        raw_text_decls = re.findall(r"\bText\s*\{", qml)
        self.assertEqual(
            len(raw_text_decls),
            1,
            "All text elements in Panel.qml must use PlainText (Text.PlainText) to prevent AutoText markup injection",
        )
        self.assertIn("textFormat: Text.PlainText", qml)

    def test_tooltips_are_sanitized(self) -> None:
        qml = (PLUGIN_DIR / "Panel.qml").read_text(encoding="utf-8")
        # Every tooltipText assignment must go through barTooltip or Store.sanitizePlainText
        tooltips = re.findall(r"tooltipText\s*:\s*([^\n]+)", qml)
        self.assertGreater(len(tooltips), 0)
        for expr in tooltips:
            self.assertTrue(
                "Store.sanitizePlainText" in expr or "root.barTooltip" in expr,
                f"Unsanitized tooltip sink: {expr}",
            )

    def test_no_bare_animation_durations(self) -> None:
        qml = (PLUGIN_DIR / "Panel.qml").read_text(encoding="utf-8")
        bare = re.findall(r"\bduration\s*:\s*\d+", qml)
        self.assertEqual(bare, [], f"Animations must use Style.duration(ms), found: {bare}")

    def test_store_sanitize_plain_text_neutralizes_markup(self) -> None:
        store_js = (PLUGIN_DIR / "Store.js").read_text(encoding="utf-8")
        self.assertIn("function sanitizePlainText", store_js)
        self.assertIn(".replace(/</g, \"&lt;\")", store_js)
        self.assertIn(".replace(/>/g, \"&gt;\")", store_js)
        self.assertIn(".replace(/&/g, \"&amp;\")", store_js)

    def test_required_marketplace_files_present(self) -> None:
        for name in ("manifest.json", "Panel.qml", "README.md", "LICENSE"):
            self.assertTrue((PLUGIN_DIR / name).is_file(), f"Missing marketplace file: {name}")


if __name__ == "__main__":
    unittest.main(verbosity=2)
