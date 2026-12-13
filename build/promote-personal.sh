#!/usr/bin/env bash
set -euo pipefail
[[ ${RUN:-} =~ ^[0-9a-f]{12}\.[[:alnum:]]{8}$ && -f ${QA_REPORT:?Informe QA_REPORT} ]]
candidate="$base/candidates/$RUN"
inputs="$base/runs/$RUN/inputs"
[[ $(cat "$base/runs/$RUN/commit") == "$COMMIT" && -f $base/runs/$RUN/test.ok ]]
[[ $(cat "$inputs/k3-experiment") == baseline && $(cat "$inputs/nvidia-policy") == private ]]
[[ $(cat "$inputs/secure-boot") == signed ]]
(
    cd "$candidate"
    gpgv --keyring "$inputs/release.gpg" SHA256SUMS.sig SHA256SUMS
    sha256sum --strict -c SHA256SUMS
)
gpgv --keyring "$inputs/release.gpg" "$QA_REPORT.sig" "$QA_REPORT"
python3 - "$QA_REPORT" "$candidate" "$(cat "$inputs/secure-boot")" <<'PY'
import hashlib
import json
from pathlib import Path
import sys

qa = json.loads(Path(sys.argv[1]).read_text())
manifest = Path(sys.argv[2]) / "SHA256SUMS"
if qa["manifest_sha256"] != hashlib.sha256(manifest.read_bytes()).hexdigest():
    raise SystemExit("QA não corresponde a este candidato.")
required = {
    "uefi_offline", "bios_live", "windows_esp_preserved", "preallocated_linux",
    "protected_source", "tamper", "cancel", "interrupted_install", "first_login",
    "recovery_rollback", "windows_boot", "k0_nouveau", "k0_nvidia", "k2_nvidia",
    "k3_nvidia", "abi32", "binpkg_replay", "clean_rebuild", "benchmark_gate",
    "peripherals", "gnome_regressions",
}
if sys.argv[3] == "signed":
    required.remove("bios_live")
    required.update({"secure_boot_ovmf", "secure_boot_rejections", "secure_boot_live_recovery",
                     "secure_boot_modules", "secure_boot_update", "windows_2023_bitlocker_tpm",
                     "calamares_graphical", "storage_empty", "storage_free", "storage_manual",
                     "storage_replace", "storage_resize", "refind_cold_boot", "firmware_rollback",
                     "windows_same_disk", "windows_separate_disks", "windows_direct_boot",
                     "locale_keyboard_wayland", "lockdown_measured_boot", "ventoy_strict_assessed"})
missing = sorted(required - {name for name, evidence in qa["passed"].items() if evidence.strip()})
if missing:
    raise SystemExit("QA pendente: " + ", ".join(missing))
PY
[[ ! -e $base/releases/$RUN ]]
destination=$(mktemp -d "$base/releases/.promotion.XXXXXXXX")
cp -a --reflink=auto "$candidate/." "$destination/"
install -m600 "$QA_REPORT" "$destination/qa.json"
install -m600 "$QA_REPORT.sig" "$destination/qa.json.sig"
mv -T -- "$destination" "$base/releases/$RUN"
