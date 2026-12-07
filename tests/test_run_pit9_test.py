import tempfile
from pathlib import Path
import tomllib
import unittest
from unittest.mock import patch

from tools import run_pit9_test as launcher
from tools.build_startlock import read_files
from tools.make_marty_disk import create_blank_1440k_image, inject_file


class CanonicalPitLauncherTests(unittest.TestCase):
    def test_legacy_alias_prepares_canonical_upstream_config_and_preserves_disk(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            install = root / "external/martypc/install"
            install.mkdir(parents=True)
            executable = root / "external/martypc/target/release/martypc.exe"
            executable.parent.mkdir(parents=True)
            executable.touch()
            for resource in ("machine", "rom"):
                (install / resource).mkdir()
                (install / resource / "fixture").touch()
            (install / "martypc-cga.toml").write_text('''[meta]
config_version = "0.5"
[machine]
config_name = "cga_studio_5160"
pit_phase = 0
randomize_pit_phase = true
randomize_cga_phase = true
cga_phase = 15
turbo = true
patch_roms = true
[machine.cpu]
dram_refresh_simulation = false
wait_states = false
[emulator]
basedir = "."
title_hacks = true
paths = [
  {resource = "machine", path = "$basedir$/machine"},
  {resource = "rom", path = "$basedir$/rom"},
]
[[emulator.scaler_preset]]
name = "default"
[[emulator.media.floppy]]
drive = 0
filename = "old.dsk"
''', encoding="utf-8")
            payload = b"\0" * 0xE00 + b"IMGLK001"
            image = create_blank_1440k_image()
            inject_file(image, payload, "TEST.COM")
            source = root / "export.dsk"
            source.write_bytes(image)
            with patch.object(launcher, "ROOT", root), \
                    patch.object(launcher, "descriptor"), \
                    patch.object(launcher.subprocess, "run") as run:
                result = launcher.prepare(source, 11)
                run.assert_not_called()
            config = tomllib.loads(Path(result["config"]).read_text())
            self.assertEqual(Path(result["executable"]), executable.resolve())
            self.assertEqual(Path(result["config"]).parent, install.resolve())
            self.assertEqual(config["machine"]["pit_phase"], 11)
            self.assertEqual(config["machine"]["cga_phase"], 0)
            self.assertFalse(config["machine"]["randomize_pit_phase"])
            self.assertFalse(config["machine"]["randomize_cga_phase"])
            self.assertTrue(config["machine"]["cpu"]["wait_states"])
            self.assertTrue(config["machine"]["cpu"]["dram_refresh_simulation"])
            self.assertFalse(config["machine"]["turbo"])
            self.assertFalse(config["machine"]["patch_roms"])
            self.assertFalse(config["emulator"]["title_hacks"])
            self.assertIn("former custom core and forced Cycle", result["notice"])
            runtime_files = read_files(bytearray(Path(result["runtime"]).read_bytes()))
            self.assertEqual(runtime_files["TEST.COM"], payload)
            self.assertIn(b"Upstream MartyPC, PIT startup offset 11", runtime_files["AUTOEXEC.BAT"])
            self.assertEqual(source.read_bytes(), image)

    def test_missing_canonical_install_does_not_use_old_research_core(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            old = root / "external/research/pit9-cycle/martypc/target/release/martypc.exe"
            old.parent.mkdir(parents=True)
            old.touch()
            with patch.object(launcher, "ROOT", root):
                with self.assertRaisesRegex(ValueError, "canonical external/martypc"):
                    launcher.prepare(root / "unused.dsk", 9)
                for phase in (-1, 12):
                    with self.assertRaisesRegex(ValueError, "0..11"):
                        launcher.prepare(root / "unused.dsk", phase)
