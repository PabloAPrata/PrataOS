#!/usr/bin/env bash
set -euo pipefail

engine=$(realpath -- "${1:?Informe o executável prata-engine}")
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
xml=$root/installer/interfaces/dbus/org.prataos.Installer1.xml
policy=$root/installer/interfaces/polkit/org.prataos.installer.policy

dbus-run-session -- bash -s -- "$engine" "$xml" "$policy" <<'SESSION'
set -euo pipefail
"$1" --session &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true' EXIT
bus=(busctl --address="$DBUS_SESSION_BUS_ADDRESS" --timeout=2s --no-pager)
name=org.prataos.Installer1
object=/org/prataos/Installer1
for attempt in {1..20}; do
    if actual=$("${bus[@]}" --xml-interface introspect "$name" "$object" 2>/dev/null); then
        break
    fi
    sleep 0.1
done
result=$("${bus[@]}" --json=short call "$name" "$object" "$name" GetInventory)
if rejected=$("${bus[@]}" call "$name" "$object" "$name" Prepare st ../sda 8589934592 2>&1); then
    echo "Prepare aceitou um caminho em vez de uma identidade persistente" >&2
    exit 1
fi
if [[ $rejected != *"Destination is ineligible, unavailable or changed"* && $rejected != *"Access denied"* ]]; then
    printf '%s\n' "$rejected" >&2
    exit 1
fi
if rejected=$("${bus[@]}" call "$name" "$object" "$name" StartTest ssb unknown confirmation false 2>&1); then
    echo "StartTest aceitou o barramento de sessão" >&2
    exit 1
fi
if [[ $rejected != *"Simulation authorization requires the system bus"* && $rejected != *"Access denied"* ]]; then
    printf '%s\n' "$rejected" >&2
    exit 1
fi
# Real production binary on a private session bus: no write request can be admitted.
for method in PrepareInstall GetOperation; do
    case "$method" in
        PrepareInstall) args=(stss fixture 68719476736 prata-qa prataqa) ;;
        GetOperation) args=(s nonexistent) ;;
    esac
    if rejected=$("${bus[@]}" call "$name" "$object" "$name" "$method" "${args[@]}" 2>&1); then
        echo "$method accepted a session bus request" >&2
        exit 1
    fi
    [[ $rejected == *"Installation requires the system bus"* || $rejected == *"Access denied"* ]]
done
python3 - "$2" "$actual" "$result" "$3" <<'PY'
import json
import sys
import xml.etree.ElementTree as ET

name = "org.prataos.Installer1"
expected = ET.parse(sys.argv[1]).getroot().find(f"./interface[@name='{name}']")
actual = ET.fromstring(sys.argv[2]).find(f"./interface[@name='{name}']")
assert actual is not None and expected is not None

def methods(interface):
    return {
        method.attrib["name"]: [(arg.attrib.get("direction"), arg.attrib["type"])
                                for arg in method.findall("arg")]
        for method in interface.findall("method")
    }

assert methods(actual) == methods(expected), methods(actual)
def signals(interface):
    return {signal.attrib["name"]: [arg.attrib["type"] for arg in signal.findall("arg")]
            for signal in interface.findall("signal")}

assert not actual.findall("property")
assert signals(actual) == signals(expected), signals(actual)
wire = json.loads(sys.argv[3])
assert wire["type"] == expected.find("./method/arg").attrib["type"], wire["type"]
[(uefi, live, architecture, cpu, memory, disks)] = wire["data"]
assert architecture and memory > 0
assert all((not eligible and reasons) if not (uefi and live) else eligible == (not reasons)
           for _, _, _, _, _, eligible, reasons in disks)

policy = ET.parse(sys.argv[4]).getroot()
actions = policy.findall("./action")
assert sorted(action.attrib["id"] for action in actions) == [
    "org.prataos.installer.simulate",
    "org.prataos.installer.write",
]
for action in actions:
    assert {setting.tag: setting.text for setting in action.findall("./defaults/*")} == {
        "allow_any": "no",
        "allow_inactive": "no",
        "allow_active": "auth_admin",
    }
    assert not action.findall("./annotate[@key='org.freedesktop.policykit.imply']")
print(f"GetInventory respondeu no barramento privado; {len(disks)} dispositivos; live verificado: {live}")
print("Prepare rejeitou um caminho arbitrário e StartTest rejeitou o barramento de sessão.")
print("A política separa simulação e gravação, sem autorização implícita ou persistente.")
PY
SESSION
