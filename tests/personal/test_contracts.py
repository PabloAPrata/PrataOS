import importlib.machinery
import importlib.util
import json
import os
from pathlib import Path
import sys
import subprocess
import tempfile
import unittest
from unittest.mock import patch


def load(name, path):
    loader = importlib.machinery.SourceFileLoader(name, str(path))
    spec = importlib.util.spec_from_loader(name, loader)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    loader.exec_module(module)
    return module


storage = load("storage", Path("installer/check-partition-plan.py"))
boot = load("installed_boot", Path("installer/configure-installed-boot.py"))
game = load("game", Path("apps/prata-gaming-mode/prata-game")) if os.name == "posix" else None
bench = load("bench", Path("benchmarks/compare.py"))


class StorageTests(unittest.TestCase):
    def setUp(self):
        self.plan = {"disk": "/dev/vdb", "diskseq": "19", "original": [], "edits": [], "reset": False}

    @patch.object(storage, "command", return_value="0 10 verity V")
    @patch.object(Path, "read_bytes")
    @patch.object(Path, "exists", autospec=True, side_effect=lambda path: path.name == "verity-install")
    @patch.object(Path, "is_dir", return_value=True)
    def test_uefi_install_checks_verity_without_inspecting_firmware(self, is_dir, exists, read, command):
        storage.require_install_mode()
        read.assert_not_called()
        command.assert_called_once_with("dmsetup", "status", "prata-verified")

    @patch.object(storage, "current_disk")
    @patch.object(Path, "read_text", return_value="20")
    def test_storage_changes_after_confirmation_fail_before_device_access(self, read, current_disk):
        with self.assertRaisesRegex(ValueError, "substitu"):
            storage.validate(self.plan)
        current_disk.assert_not_called()

    @patch.object(storage, "validate_gpt")
    @patch.object(storage, "current_disk")
    @patch.object(Path, "read_text", return_value="19")
    def test_protected_esp_and_windows_partitions_are_preserved(self, read, current_disk, validate_gpt):
        parts = [{"path": "/dev/vdb1", "parttype": storage.EFI, "fstype": "vfat"},
                 {"path": "/dev/vdb2", "parttype": storage.BASIC_DATA, "fstype": "ntfs"}]
        current_disk.return_value = ({"pttype": "gpt"}, parts)
        storage.validate(self.plan)
        for part in parts:
            self.plan["edits"] = [{"path": part["path"], "resize": False}]
            with self.assertRaisesRegex(ValueError, "protegida"):
                storage.validate(self.plan)

    @patch.object(storage, "validate_gpt")
    @patch.object(storage, "current_disk")
    @patch.object(Path, "read_text", return_value="19")
    def test_unsupported_resize_is_not_hidden_by_format_job(self, read, current_disk, validate_gpt):
        current_disk.return_value = ({"pttype": "gpt"}, [
            {"path": "/dev/vdb1", "parttype": "", "fstype": "xfs"},
        ])
        self.plan["edits"] = [{"path": "/dev/vdb1", "resize": True}, {"path": "/dev/vdb1", "resize": False}]
        with self.assertRaisesRegex(ValueError, "Redimensionamento"):
            storage.validate(self.plan)


class FirmwareTests(unittest.TestCase):
    def setUp(self):
        self.uuid = "11111111-0000-0000-0000-000000000000"
        self.windows = boot.Entry(True, "22222222-0000-0000-0000-000000000000", boot.WINDOWS_LOADER.lower())
        self.refind = boot.Entry(True, self.uuid, boot.REFIND_LOADER.lower())
        self.original = boot.Firmware(("0001",), "", {"0001": self.windows})
        self.created = boot.Firmware(("0001",), "", {"0001": self.windows, "0002": self.refind})

    @patch.object(boot.Firmware, "read")
    @patch.object(boot, "command")
    def test_installs_refind_first_and_reuses_matching_entry(self, command, firmware):
        verified = boot.Firmware(("0002", "0001"), "", self.created.entries)
        firmware.side_effect = [self.original, self.created, verified, verified, verified]
        boot.configure_firmware("/dev/vdb", 1, self.uuid)
        self.assertIn("--create-only", command.call_args_list[0].args)
        command.assert_called_with("efibootmgr", "--bootorder", "0002,0001")
        command.reset_mock()
        boot.configure_firmware("/dev/vdb", 1, self.uuid)
        command.assert_not_called()

    @patch.object(boot.Firmware, "read")
    @patch.object(boot, "command")
    def test_rolls_back_failed_boot_order_verification(self, command, firmware):
        firmware.side_effect = [self.original, self.created, self.created, self.original]
        with self.assertRaisesRegex(ValueError, "confirmou"):
            boot.configure_firmware("/dev/vdb", 1, self.uuid)
        self.assertEqual(command.call_args_list[-2].args, ("efibootmgr", "--bootorder", "0001"))
        command.assert_called_with("efibootmgr", "--bootnum", "0002", "--delete-bootnum")

    @patch.object(boot.Firmware, "read")
    @patch.object(boot, "command")
    def test_removes_only_the_entry_left_by_a_failed_creation(self, command, firmware):
        firmware.side_effect = [self.original, self.created, self.original]
        command.side_effect = [subprocess.CalledProcessError(1, "efibootmgr"), ""]
        with self.assertRaises(subprocess.CalledProcessError):
            boot.configure_firmware("/dev/vdb", 1, self.uuid)
        command.assert_called_with("efibootmgr", "--bootnum", "0002", "--delete-bootnum")

    @patch.object(boot, "command")
    def test_parses_gpt_loader_and_preserves_non_disk_entry(self, command):
        command.return_value = (
            "BootOrder: 0002,0003\n"
            f"Boot0002* PrataOS HD(1,GPT,{self.uuid},0x800,0x4000)/File({boot.REFIND_LOADER})\n"
            "Boot0003* UEFI Shell PciRoot(0x0)\n"
        )
        result = boot.Firmware.read()
        self.assertEqual(result.exact(self.uuid, boot.REFIND_LOADER), ["0002"])
        self.assertEqual(result.entries["0003"], boot.Entry(True, "", ""))

    @patch.object(boot.Firmware, "read")
    @patch.object(boot, "configure_menu")
    @patch.object(boot, "partitions_on_host")
    @patch.object(boot.filecmp, "cmp", return_value=True)
    @patch.object(boot, "command")
    @patch.object(Path, "is_dir", return_value=True)
    @patch.object(Path, "exists", autospec=True, side_effect=lambda path: path.name == "verity-install")
    def test_install_uses_dedicated_esp_without_changing_nvram(self, exists, is_dir, command, compare, parts, menu, read):
        root = Path("/tmp/calamares-root-qa")
        command.return_value = json.dumps({"filesystems": [{"source": "/dev/vda1", "fstype": "vfat"}]})
        parts.return_value = [{"path": "/dev/vda1", "parttype": boot.ESP_GUID}]
        boot.configure(root)
        self.assertEqual(compare.call_count, 3)
        menu.assert_called_once_with(root / "boot/efi", root / "usr/share/prata/secure-boot", None,
                                     prata_default="PrataOS K0 (Recovery)")
        command.assert_called_with("sync", "-f", str(root))
        read.assert_not_called()


class WindowsDiscoveryTests(unittest.TestCase):
    def setUp(self):
        self.usb = {"path": "/dev/sda", "maj:min": "8:0", "type": "disk"}
        self.media = {"path": "/dev/sda2", "pkname": "/dev/sda", "maj:min": "8:2", "type": "part",
                      "start": 128, "size": 138223616, "parttype": boot.ESP_GUID, "fstype": "vfat",
                      "partuuid": "11111111-0000-0000-0000-000000000000"}
        self.windows = dict(self.media, path="/dev/sdb1", pkname="sdb", **{"maj:min": "8:17"},
                            partuuid="22222222-0000-0000-0000-000000000000")
        self.firmware = boot.Firmware((), "", {})
        self.mount_info = {"maj:min": "8:0", "fstype": "iso9660", "options": "ro,nodev,nosuid"}

    @patch.object(boot, "iso_image_span", return_value=(65536, 138223616))
    @patch.object(boot, "command")
    def test_skips_exact_hybrid_esp_and_probes_windows(self, command, image_span):
        probes = []

        def run(*args):
            if args[0] == "findmnt":
                return json.dumps({"filesystems": [self.mount_info]})
            if args[0] == "mount":
                probes.append(args[-2])
                self.assertEqual(args[4], "ro,nodev,noexec,nosuid")
                self.assertEqual(args[-2], self.windows["path"])
                loader = Path(args[-1], "EFI/Microsoft/Boot/bootmgfw.efi")
                loader.parent.mkdir(parents=True)
                loader.touch()

        command.side_effect = run
        result = boot.find_windows([self.usb, self.media, self.windows], "", self.firmware)
        self.assertEqual(result, self.windows["partuuid"])
        self.assertEqual(probes, [self.windows["path"]])
        image_span.assert_called_once_with(boot.LIVE_SOURCE / "boot/efi.img", "8:0")

    @patch.object(boot, "iso_image_span", return_value=(65536, 138223616))
    @patch.object(boot, "command")
    def test_unreadable_esp_blocks_with_mount_error(self, command, image_span):
        windows_entry = boot.Entry(True, self.media["partuuid"], boot.WINDOWS_LOADER.lower())
        confirmed_windows = boot.Firmware(("0001",), "", {"0001": windows_entry})
        for disk, mount, span, firmware in (
            (self.usb, self.mount_info, (65536, 138223616), confirmed_windows),
            (self.usb, self.mount_info, (131072, 138223616), self.firmware),
            (self.usb, dict(self.mount_info, options="rw"), (65536, 138223616), self.firmware),
            (dict(self.usb, type="rom"), self.mount_info, (65536, 138223616), self.firmware),
            (dict(self.usb, type="loop"), self.mount_info, (65536, 138223616), self.firmware),
        ):
            with self.subTest(disk=disk, mount=mount, span=span, firmware=firmware):
                image_span.return_value = span
                command.side_effect = [json.dumps({"filesystems": [mount]}),
                                       subprocess.CalledProcessError(32, "mount", stderr="erro real do FAT")]
                with self.assertRaisesRegex(ValueError, r"/dev/sda2.*erro real do FAT"):
                    boot.find_windows([disk, self.media], "", firmware)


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


@unittest.skipIf(game is None, "O Gaming Mode exige fcntl e sockets do Linux")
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
