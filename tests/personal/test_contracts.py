import importlib.machinery
import importlib.util
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch


def load(name, path):
    loader = importlib.machinery.SourceFileLoader(name, str(path))
    spec = importlib.util.spec_from_loader(name, loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


storage = load("storage", Path("installer/calamares/prata-storage/main.py"))
keyboard = load("keyboard", Path("installer/calamares/prata-keyboard/main.py"))
game = load("game", Path("apps/prata-gaming-mode/prata-game"))
bench = load("bench", Path("benchmarks/compare.py"))


class StorageTests(unittest.TestCase):
    def setUp(self):
        self.disk = {"type": "disk", "path": "/dev/sdb", "size": 40 * 1024**3,
                     "mountpoints": [None], "pttype": None, "maj:min": "8:16"}

    @patch.object(storage, "signature_free")
    @patch.object(storage, "device")
    def test_rejects_source_disk(self, device, signature_free):
        self.disk["children"] = [{"type": "part", "path": "/dev/sdb1",
                                  "mountpoints": ["/run/initramfs/live"]}]
        device.return_value = self.disk
        with self.assertRaisesRegex(ValueError, "em uso"):
            storage.check_target("ata-test", [])
        signature_free.assert_not_called()

    @patch.object(storage, "signature_free")
    @patch.object(storage, "device")
    @patch.object(Path, "read_text", return_value="19")
    def test_prepared_does_not_accept_partition_from_another_disk(self, sysfs, device, signature_free):
        self.disk["pttype"] = "gpt"
        esp = {"type": "part", "path": "/dev/sda1", "parttype": storage.ESP_TYPE,
               "size": 1024**3}
        root = {"type": "part", "path": "/dev/sdb1", "parttype": storage.LINUX_TYPE,
                "size": 32 * 1024**3}
        self.disk["children"] = [root]
        device.side_effect = [self.disk, esp, root]
        with self.assertRaisesRegex(ValueError, "fora do disco"):
            storage.check_target("ata-test", ["esp", "root"])
        signature_free.assert_not_called()

    @patch.object(storage, "SECURE_INSTALL")
    @patch.object(storage, "signature_free")
    @patch.object(storage, "device")
    @patch.object(Path, "read_text", return_value="19")
    def test_secure_storage_requires_unique_discoverable_root(self, sysfs, device, signature_free, marker):
        marker.exists.return_value = True
        self.disk["pttype"] = "gpt"
        esp = {"type": "part", "path": "/dev/sdb1", "parttype": storage.ESP_TYPE,
               "size": 1024**3}
        root = {"type": "part", "path": "/dev/sdb2", "parttype": storage.SECURE_LINUX_TYPE,
                "size": 32 * 1024**3}
        self.disk["children"] = [esp, root]
        device.side_effect = [self.disk, esp, root]
        self.assertEqual(storage.check_target("ata-test", ["esp", "root"]), (self.disk, [esp, root]))
        self.disk["children"].append(dict(root, path="/dev/sdb3"))
        device.side_effect = [self.disk, esp, root]
        with self.assertRaisesRegex(ValueError, "outra partição"):
            storage.check_target("ata-test", ["esp", "root"])

    @patch.object(Path, "read_bytes")
    def test_secure_live_requires_enforcement(self, read):
        read.side_effect = [b"\x06\0\0\0\x01", b"\x06\0\0\0\0"]
        storage.require_secure_boot()
        read.side_effect = [b"\x06\0\0\0\x01", b"\x06\0\0\0\x01"]
        with self.assertRaisesRegex(ValueError, "Setup Mode"):
            storage.require_secure_boot()



    def test_free_extents_respect_existing_partitions_and_alignment(self):
        sector = 4096
        table = {"sectorsize": sector, "firstlba": 6, "lastlba": 100 * storage.GIB // sector - 6,
                 "partitions": [{"start": 256, "size": 1000},
                                {"start": 50 * storage.GIB // sector, "size": 4096}]}
        self.assertEqual(list(storage.free_extents(table)),
                         [(1280, 50 * storage.GIB // sector),
                          (50 * storage.GIB // sector + 4096, (table["lastlba"] + 1) // 256 * 256)])
        table["partitions"][1]["start"] = 1000
        with self.assertRaisesRegex(ValueError, "sobreposição"):
            list(storage.free_extents(table))

    @patch.object(storage, "command")
    @patch.object(storage, "check_target")
    @patch.object(storage, "verify_payload")
    @patch.object(storage, "require_install_mode")
    def test_storage_changes_after_confirmation_prevent_any_write(self, mode, payload, check, command):
        plan = {"mode": "empty", "disk_id": "virtio-TEST", "part_ids": [],
                "disk": dict(self.disk, diskseq="19"), "partitions": [], "gpt": None}
        check.return_value = dict(self.disk, diskseq="20"), []
        with self.assertRaisesRegex(ValueError, "mudou"):
            storage.apply_storage(plan)
        payload.assert_called_once()
        command.assert_not_called()

    @unittest.skipUnless(shutil.which("sfdisk"), "sfdisk ausente para GPT em arquivo")
    def test_append_to_gpt_preserves_existing_partition_bytes(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp, "disk.raw")
            with path.open("wb") as disk:
                disk.truncate(50 * storage.GIB)
            storage.command("sfdisk", "--quiet", str(path),
                            input='label: gpt\nsize=40MiB,type=U,name="EFI Windows"\nsize=12MiB,type=linux\n')
            storage.require_protective_mbr(path)
            device = {"path": str(path)}
            table = storage.read_gpt(device)
            marker = b"Windows fixture"
            with path.open("r+b") as disk:
                for part in table["partitions"]:
                    disk.seek(part["start"] * 512)
                    disk.write(marker)
            start, stop = next(storage.free_extents(table))
            shapes = storage.partition_shapes(table, start, stop)
            ids = ["22000000-0000-0000-0000-000000000003", "22000000-0000-0000-0000-000000000004"]
            spec = "".join(f"start={first},size={size},type={kind},uuid={part_id}\n"
                           for (first, size, kind), part_id in zip(shapes, ids))
            storage.command("sfdisk", "--append", "--wipe", "never", "--wipe-partitions", "never",
                            str(path), input=spec)
            after = storage.read_gpt(device)
            storage.verify_appended(table, after, ids, shapes)
            with path.open("r+b") as disk:
                for part in table["partitions"]:
                    disk.seek(part["start"] * 512)
                    self.assertEqual(disk.read(len(marker)), marker)
                disk.seek(466)
                disk.write(b"\x07")
            with self.assertRaisesRegex(ValueError, "híbrido"):
                storage.require_protective_mbr(path)
            after["partitions"][0]["name"] = "modified"
            with self.assertRaisesRegex(ValueError, "diverge"):
                storage.verify_appended(table, after, ids, shapes)


class KeyboardTests(unittest.TestCase):
    def test_persistence_config_handles_br_and_international(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            xorg = root / "etc/X11/xorg.conf.d"
            xorg.mkdir(parents=True)
            for selected, variant in (("br", ""), ("us+intl", "intl")):
                keyboard.write_keyboard(root, selected)
                config = (xorg / "00-keyboard.conf").read_text()
                self.assertIn(f'Option "XkbLayout" "{selected.partition("+")[0]}"', config)
                self.assertIn(f'Option "XkbVariant" "{variant}"', config)
            with self.assertRaisesRegex(ValueError, "XKB"):
                keyboard.write_keyboard(root, 'us+intl"')


class RefindTests(unittest.TestCase):
    def test_windows_precedes_prata_and_can_be_replaced(self):
        config = ('default_selection "Windows Boot Manager"\n'
                  'scanfor manual\n'
                  'menuentry "PrataOS K3" {\n    loader /EFI/PrataOS/k3.efi\n}\n'
                  'menuentry "PrataOS K0 (Recovery)" {\n    loader /EFI/PrataOS/k0.efi\n}\n')

        def render(source, partuuid):
            return subprocess.run(
                ["awk", "-v", f"partuuid={partuuid}", "-f", "boot/refind-windows.awk"],
                input=source, text=True, capture_output=True, check=True,
            ).stdout

        first = render(config, "11111111-0000-0000-0000-000000000000")
        second = render(first, "22222222-0000-0000-0000-000000000000")
        self.assertEqual([line for line in second.splitlines() if line.startswith("menuentry ")], [
            'menuentry "Windows Boot Manager" {',
            'menuentry "PrataOS K3" {',
            'menuentry "PrataOS K0 (Recovery)" {',
        ])
        self.assertIn('default_selection "Windows Boot Manager"', second)
        self.assertIn("    volume 22222222-0000-0000-0000-000000000000", second)
        self.assertNotIn("11111111", second)


class LeaseTests(unittest.TestCase):
    @patch.object(game, "scope_populated", side_effect=[True, True, False, True, False])
    def test_disable_and_reconcile_multiple_scopes(self, populated):
        with tempfile.TemporaryDirectory() as folder:
            runtime = Path(folder)
            first = "prata-game-" + "0" * 32 + ".scope"
            second = "prata-game-" + "1" * 32 + ".scope"
            game.write_state(runtime, first, {})
            game.write_state(runtime, second, {})
            game.write_state(runtime, "manual", {})
            self.assertEqual(game.state(runtime)["scopes"], [first, second])
            game.write_state(runtime, "disabled", {})
            (runtime / "manual").unlink()
            self.assertEqual(game.state(runtime), {"enabled": False, "manual": False, "scopes": [second]})
            self.assertEqual(game.state(runtime)["scopes"], [])


class BenchmarkTests(unittest.TestCase):
    def test_gate_requires_gain_above_noise_and_consistent_pairs(self):
        with tempfile.TemporaryDirectory() as folder:
            csv = Path(folder) / "pairs.csv"
            csv.write_text("pair,a_p99_ms,b_p99_ms,a_throughput,b_throughput,a_boot_s,b_boot_s\n"
                           + "".join(f"{i},20,{b},100,99,10,10\n" for i, b in enumerate([19, 19, 19, 19, 20.5])))
            self.assertTrue(bench.evaluate(csv, noise=1)["frame_gate"])
            self.assertFalse(bench.evaluate(csv, noise=6)["frame_gate"])
