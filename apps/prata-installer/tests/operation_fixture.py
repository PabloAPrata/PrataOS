"""Read-only fake GetOperation service for isolated Qt QA."""
import dbus
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

SERVICE = "org.prataos.Installer1"
PHASES = ["validate", "verify_media", "storage", "deploy", "configure", "boot", "finalize"]

class Engine(dbus.service.Object):
    def __init__(self, name):
        super().__init__(name, "/org/prataos/Installer1")
        self.calls = {}

    @dbus.service.method(SERVICE, in_signature="s", out_signature="(sass)")
    def GetOperation(self, operation):
        count = self.calls.get(operation, 0) + 1
        self.calls[operation] = count
        suffix = operation[-1]
        if suffix == "1":
            return ("running", PHASES[:2], "-") if count == 1 else ("succeeded", PHASES, "-")
        if suffix == "2":
            return "succeeded", PHASES[:2], "-"
        if suffix == "3":
            return "running", PHASES[:2], "-"
        if suffix == "4":
            return "failed", PHASES, "cleanup_failed"
        if suffix == "5":
            return ("running", PHASES[:3], "-") if count == 1 else ("running", PHASES[:1], "-")
        return "indeterminate", PHASES[:1], "outcome_unconfirmed"

DBusGMainLoop(set_as_default=True)
name = dbus.service.BusName(SERVICE, bus=dbus.SessionBus(), do_not_queue=True)
engine = Engine(name)
GLib.MainLoop().run()
