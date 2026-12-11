#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname -- "$0")/../.."
find boot build config/dracut installer tests/personal -type f -name '*.sh' -print0 | xargs -0 -n1 bash -n
python3 -m unittest discover -s tests/personal -p 'test_*.py'
bash tests/personal/check-payload.sh
bash tests/personal/check-build-recovery.sh
bash tests/personal/check-input-archive.sh
bash tests/personal/check-live-wrapper.sh
bash tests/personal/check-ventoy.sh
bash tests/personal/check-uki-sections.sh
bash tests/personal/check-qa-esp.sh
bash tests/personal/check-repack-installer.sh
