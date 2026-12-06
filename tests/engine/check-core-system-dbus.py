#!/usr/bin/env python3
"""Exercise the production D-Bus methods against Polkit in the Gentoo QA VM."""

import argparse
import os

import dbus


BUS_NAME = "org.prataos.Installer1"
OBJECT_PATH = "/org/prataos/Installer1"


def installer(bus):
    return dbus.Interface(bus.get_object(BUS_NAME, OBJECT_PATH), BUS_NAME)


def expect_error(client, plan_id, confirmation, name, message):
    try:
        client.StartTest(plan_id, confirmation, False, timeout=100)
    except dbus.DBusException as error:
        assert error.get_dbus_name() == f"org.freedesktop.DBus.Error.{name}", error
        assert message in error.get_dbus_message(), error
    else:
        raise AssertionError(f"Expected access denial containing {message!r}")


def require_active_wayland_session(bus):
    logind = "org.freedesktop.login1"
    manager = dbus.Interface(bus.get_object(logind, "/org/freedesktop/login1"), f"{logind}.Manager")
    pid = dbus.UInt32(os.getpid())
    try:
        path = manager.GetSessionByPID(pid)
    except dbus.DBusException as error:
        if error.get_dbus_name() != f"{logind}.NoSessionForPID":
            raise
        user_path = manager.GetUserByPID(pid)
        user = dbus.Interface(bus.get_object(logind, user_path), "org.freedesktop.DBus.Properties")
        assert user.Get(f"{logind}.User", "UID") == os.getuid()
        _, path = user.Get(f"{logind}.User", "Display")
        assert path != "/", "No graphical display session"
    session = dbus.Interface(bus.get_object(logind, path), "org.freedesktop.DBus.Properties")
    properties = session.GetAll(f"{logind}.Session")
    assert os.getuid() != 0 and properties["User"][0] == os.getuid(), "Session UID mismatch"
    assert properties["Class"] == "user", properties["Class"]
    assert properties["Active"] and not properties["Remote"], properties["Id"]
    assert properties["Type"] == "wayland" and properties["Seat"][0] == "seat0", properties["Id"]
    print(f"Active local Wayland caller in session {properties['Id']}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target_device", help="kernel path of the disposable scsi_debug target")
    parser.add_argument("media_device", help="kernel path of the read-only ISO device")
    parser.add_argument("outcome", choices=("simulated", "cancelled", "denied", "challenge", "preflight-failed"))
    parser.add_argument("--interactive", action="store_true", help="request the real Polkit dialog")
    args = parser.parse_args()
    if (args.interactive and args.outcome not in ("simulated", "cancelled", "denied")) or (
        args.outcome in ("cancelled", "denied") and not args.interactive
    ):
        parser.error("interactive authorization requires a simulated, cancelled or denied result")

    bus = dbus.SystemBus(private=True)
    if args.interactive or args.outcome == "challenge":
        require_active_wayland_session(bus)
    client = installer(bus)
    uefi, live_verified, _, _, _, disks = client.GetInventory()
    assert uefi and live_verified, "Engine must identify the source of the Core ISO"
    (media,) = (disk for disk in disks if disk[1] == args.media_device)
    assert not media[5] and "live-media" in media[6], media
    (target,) = (disk for disk in disks if disk[1] == args.target_device)
    assert target[0] and target[2] == "scsi_debug" and target[5], target
    plan_id, device_id, _, size, _, _, _, confirmation = client.Prepare(target[0], target[4])
    assert (device_id, size) == (target[0], target[4]), "Review differs from inventory"

    other_bus = dbus.SystemBus(private=True)
    try:
        expect_error(installer(other_bus), plan_id, confirmation, "InvalidArgs", "Plan unavailable")
    finally:
        other_bus.close()

    if args.outcome in ("simulated", "cancelled"):
        if args.interactive:
            print("Requesting interactive StartTest with a fresh plan", flush=True)
        assert client.StartTest(plan_id, confirmation, args.interactive, timeout=150) == args.outcome
    elif args.outcome == "preflight-failed":
        expect_error(client, plan_id, confirmation, "Failed", "Could not verify the signed Core preflight")
    elif args.outcome == "challenge":
        expect_error(client, plan_id, confirmation, "AccessDenied", "Polkit authentication required")
    else:
        print("Requesting interactive StartTest with a fresh plan", flush=True)
        try:
            client.StartTest(plan_id, confirmation, True, timeout=150)
        except dbus.DBusException as error:
            assert error.get_dbus_name() == "org.freedesktop.DBus.Error.AccessDenied", error
            assert "Polkit denied the simulation" in error.get_dbus_message(), error
        else:
            raise AssertionError("Expected access denial containing 'Polkit denied the simulation'")
    expect_error(client, plan_id, confirmation, "InvalidArgs", "Plan unavailable")
    bus.close()
    print(f"D-Bus outcome={args.outcome}; media excluded, caller isolated, plan consumed")


if __name__ == "__main__":
    main()
