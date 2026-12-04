#!/usr/bin/env bash
set -euo pipefail

# Run as the user of the active graphical session.
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
sink=$(pactl get-default-sink)
[[ $sink == alsa_output.* ]]
pactl info | grep -F 'PipeWire'
systemctl --user is-active pipewire pipewire-pulse wireplumber
printf 'Saída ALSA: %s\n' "$sink"
python3 - "$work/tone.wav" <<'PY'
import math
import struct
import sys
import wave

with wave.open(sys.argv[1], "wb") as output:
    output.setparams((1, 2, 48000, 0, "NONE", "not compressed"))
    output.writeframes(b"".join(
        struct.pack("<h", int(3500 * math.sin(math.tau * 440 * n / 48000)))
        for n in range(48000)
    ))
PY
timeout 5s parecord --device="${sink}.monitor" --raw --format=s16le \
    --rate=48000 --channels=1 > "$work/monitor.raw" &
recorder=$!
sleep 0.4
paplay --device="$sink" "$work/tone.wav"
status=0
wait "$recorder" || status=$?
[[ $status == 0 || $status == 124 ]]
python3 - "$work/monitor.raw" <<'PY'
import math
import struct
import sys
from pathlib import Path

samples = [sample for (sample,) in struct.iter_unpack("<h", Path(sys.argv[1]).read_bytes())]
assert len(samples) >= 48000, "Captura insuficiente"
best = 0
for start in range(0, len(samples) - 4799, 4800):
    window = samples[start:start + 4800]
    phase = [math.tau * 440 * n / 48000 for n in range(len(window))]
    real = sum(sample * math.cos(angle) for sample, angle in zip(window, phase))
    imag = sum(sample * math.sin(angle) for sample, angle in zip(window, phase))
    best = max(best, 2 * math.hypot(real, imag) / len(window))
assert best > 100, "O tom de 440 Hz não chegou ao monitor da saída ALSA"
print(f"Tom de 440 Hz confirmado no monitor da saída (amplitude {best:.0f}).")
PY
