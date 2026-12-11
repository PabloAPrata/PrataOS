"""Check the effective Kconfig changes allowed during the K3 recovery."""

import re
import sys
from pathlib import Path


def config(path):
    values = {}
    for line in path.read_text().splitlines():
        if match := re.fullmatch(r"(CONFIG_[A-Za-z0-9_]+)=(.*)", line):
            key, value = match.groups()
            values[key] = value
    return values


def main(before, after, base):
    old, new, k2 = map(config, (before, after, base))
    drivers = {"CONFIG_IWL3945", "CONFIG_IWL4965"}
    depends_on_legacy = {"CONFIG_IWLEGACY_DEBUG", "CONFIG_IWLEGACY_DEBUGFS"}
    legacy = "CONFIG_IWLEGACY"
    for symbol in sorted(drivers | depends_on_legacy | {legacy}):
        if new.get(symbol, "n") != "n":
            raise SystemExit(f"O ramo de Wi-Fi legado ainda está ativo: {symbol}={new[symbol]}")

    allowed = drivers | {legacy}
    if old.get(legacy) in {"m", "y"}:
        # These debug options depend on IWLEGACY. It also selects the LED helpers.
        allowed |= depends_on_legacy | {"CONFIG_LEDS_TRIGGERS", "CONFIG_MAC80211_LEDS"}

    panic = "CONFIG_BOOTPARAM_SOFTLOCKUP_PANIC"
    if k2.get(panic) == "y" and new.get(panic) != "1":
        raise SystemExit("O K3 perdeu a política de panic por soft lockup do K2.")
    for symbol in sorted(old.keys() | new.keys()):
        previous, current = old.get(symbol, "n"), new.get(symbol, "n")
        if previous == current or (symbol in allowed and current == "n"):
            continue
        if symbol == panic and k2.get(panic) == "y" and (previous, current) == ("0", "1"):
            continue
        raise SystemExit(f"Diferença efetiva fora da correção Kconfig: {symbol} {previous} -> {current}")


if __name__ == "__main__":
    main(*map(Path, sys.argv[1:]))
