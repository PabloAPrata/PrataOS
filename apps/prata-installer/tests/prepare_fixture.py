"""Provide deterministic inventory and plan replies on a disposable D-Bus session."""

import dbus
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib


SERVICE = "org.prataos.Installer1"
CAPACITY = 9_007_199_254_740_993


class Engine(dbus.service.Object):
    @dbus.service.method(SERVICE, out_signature="(bbssta(sssstbas))")
    def GetInventory(self):
        disks = [
            (device, f"/dev/qa{index}", "QA drive", "usb", CAPACITY, True, [])
            for index, device in enumerate(("wwn-qa", "wwn-changed", "wwn-denied"))
        ]
        return True, True, "x86_64", "QA CPU", 8 * 1024**3, disks

    @dbus.service.method(SERVICE, in_signature="st", out_signature="(ssstutass)")
    def Prepare(self, device, bytes_expected):
        if bytes_expected != CAPACITY or device == "wwn-denied":
            raise dbus.exceptions.DBusException("Destination was rejected", name="org.freedesktop.DBus.Error.AccessDenied")
        returned_id = "wwn-replaced" if device == "wwn-changed" else device
        return ("qa-plan", returned_id, "QA plan drive", CAPACITY, 1, 2 * 1024**3,
                ["gpt", "fat32", "btrfs", "@root"], f"SIMULAR {device} {CAPACITY}")


DBusGMainLoop(set_as_default=True)
name = dbus.service.BusName(SERVICE, bus=dbus.SessionBus(), do_not_queue=True)
engine = Engine(name, "/org/prataos/Installer1")
GLib.MainLoop().run()
