"""Provide inventory, plan and simulation replies on a disposable D-Bus session."""

from time import sleep

import dbus
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib


SERVICE = "org.prataos.Installer1"
CAPACITY = 9_007_199_254_740_993


class Engine(dbus.service.Object):
    def __init__(self, name, path):
        super().__init__(name, path)
        self.plans = {}

    @dbus.service.method(SERVICE, out_signature="(bbssta(sssstbas))")
    def GetInventory(self):
        disks = [
            (device, f"/dev/qa{index}", "QA drive", "usb", CAPACITY, True, [])
            for index, device in enumerate(("wwn-qa", "wwn-changed", "wwn-denied",
                                           "wwn-auth-denied", "wwn-auth-cancelled", "wwn-preflight-failed", "wwn-interrupt"))
        ]
        return True, True, "x86_64", "QA CPU", 8 * 1024**3, disks

    @dbus.service.method(SERVICE, in_signature="st", out_signature="(ssstutass)", sender_keyword="sender")
    def Prepare(self, device, bytes_expected, sender):
        if bytes_expected != CAPACITY or device == "wwn-denied":
            raise dbus.exceptions.DBusException("Destination was rejected", name="org.freedesktop.DBus.Error.AccessDenied")
        returned_id = "wwn-replaced" if device == "wwn-changed" else device
        phrase = f"SIMULAR {device} {CAPACITY}"
        self.plans[sender] = (device, "qa-plan", phrase)
        return ("qa-plan", returned_id, "QA plan drive", CAPACITY, 1, 2 * 1024**3,
                ["gpt", "fat32", "btrfs", "@root"], phrase)

    @dbus.service.method(SERVICE, in_signature="ssb", out_signature="s", sender_keyword="sender")
    def StartTest(self, plan_id, phrase, allow_interaction, sender):
        plan = self.plans.pop(sender, None)
        if plan is None or plan[1:] != (plan_id, phrase) or not allow_interaction:
            raise dbus.exceptions.DBusException("Plan unavailable", name="org.freedesktop.DBus.Error.InvalidArgs")
        if plan[0] == "wwn-auth-denied":
            raise dbus.exceptions.DBusException("Authorization denied", name="org.freedesktop.DBus.Error.AccessDenied")
        if plan[0] == "wwn-auth-cancelled":
            return "cancelled"
        if plan[0] == "wwn-preflight-failed":
            raise dbus.exceptions.DBusException("Preflight failed", name="org.freedesktop.DBus.Error.Failed")
        if plan[0] == "wwn-interrupt":
            sleep(1)
        return "simulated"


DBusGMainLoop(set_as_default=True)
name = dbus.service.BusName(SERVICE, bus=dbus.SessionBus(), do_not_queue=True)
engine = Engine(name, "/org/prataos/Installer1")
GLib.MainLoop().run()
