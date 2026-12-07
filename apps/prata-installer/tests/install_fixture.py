"""Private D-Bus QA only: validate credentials; never run an installer."""
import dbus
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib
import fcntl
import os
import struct

SERVICE = "org.prataos.Installer1"
PLAN = "11111111-1111-4111-8111-111111111111"
OPERATION = "22222222-2222-4222-8222-222222222222"
PHASES = ["validate", "verify_media", "storage", "deploy", "configure", "boot", "finalize"]
LAYOUT = ["gpt", "fat32", "btrfs", "@root", "@home", "@games", "@ai", "@render", "@cache", "@snapshots", "@swap"]

class Engine(dbus.service.Object):
    def __init__(self, name):
        super().__init__(name, "/org/prataos/Installer1")
        self.plans = {}
        self.operations = set()

    @dbus.service.method(SERVICE, in_signature="", out_signature="(bbssta(sssstbas))")
    def GetInventory(self):
        # Invented inventory only. No /dev access, no system bus.
        rows = [("fixture", "/dev/qa-fixture", "QA virtual fixture", "nvme", 64 * 2**30, True, []),
                ("denied", "/dev/qa-denied", "QA refusal", "nvme", 64 * 2**30, True, []),
                ("ambiguous", "/dev/qa-ambiguous", "QA unconfirmed", "nvme", 64 * 2**30, True, []),
                ("qa-media", "/dev/qa-media", "QA protected media", "usb", 8 * 2**30, False, ["live-media"])]
        return True, True, "amd64", "QA virtual CPU", 8 * 2**30, rows

    @dbus.service.method(SERVICE, in_signature="stssss", out_signature="(ssstutass)", sender_keyword="sender")
    def PrepareInstall(self, device, size, hostname, user, full_name, keyboard, sender=None):
        confirmation = f"FORMATAR {device} {size}"
        self.plans[sender] = (device, confirmation, hostname, user, full_name, keyboard)
        return (PLAN, device, "QA virtual fixture", size, 120, 2**31, LAYOUT,
                "SIMULAR invalid" if device == "bad-review" else confirmation)

    @dbus.service.method(SERVICE, in_signature="ssbh", out_signature="s", sender_keyword="sender")
    def StartInstall(self, plan, confirmation, interaction, credentials, sender=None):
        fd = credentials.take()
        try:
            required = fcntl.F_SEAL_WRITE | fcntl.F_SEAL_GROW | fcntl.F_SEAL_SHRINK | fcntl.F_SEAL_SEAL
            valid = fcntl.fcntl(fd, fcntl.F_GET_SEALS) & required == required
            data = os.pread(fd, 2065, 0)
            expected = struct.pack("<4sHHII", b"PRCR", 1, 0, 7, 7) + b"qa-userqa-root"
            reviewed = self.plans.pop(sender, None)
            if not (valid and data == expected and plan == PLAN and interaction and reviewed and
                    confirmation == reviewed[1] and reviewed[2:] == ("prata-qa", "prataqa", "Prata QA", "us-intl")):
                raise dbus.exceptions.DBusException("invalid fixture request", name="org.freedesktop.DBus.Error.InvalidArgs")
        finally:
            os.close(fd)
        if reviewed[0] == "denied":
            raise dbus.exceptions.DBusException("denied", name="org.freedesktop.DBus.Error.AccessDenied")
        if reviewed[0] == "ambiguous":
            raise dbus.exceptions.DBusException("unconfirmed", name="org.freedesktop.DBus.Error.NoReply")
        if reviewed[0] == "bad-id":
            return PLAN
        self.operations.add(sender)
        return OPERATION

    @dbus.service.method(SERVICE, in_signature="s", out_signature="(sass)", sender_keyword="sender")
    def GetOperation(self, operation, sender=None):
        if operation != OPERATION or sender not in self.operations:
            raise dbus.exceptions.DBusException("denied", name="org.freedesktop.DBus.Error.AccessDenied")
        return "succeeded", PHASES, "-"

DBusGMainLoop(set_as_default=True)
name = dbus.service.BusName(SERVICE, bus=dbus.SessionBus(), do_not_queue=True)
engine = Engine(name)
GLib.MainLoop().run()
