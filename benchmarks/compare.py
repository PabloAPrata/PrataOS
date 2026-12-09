#!/usr/bin/env python3
"""Apply the Personal Performance gate to paired, measured runs."""

import argparse
import csv
import json
import math
from pathlib import Path
from statistics import median


def evaluate(path, minimum=3, noise=0):
    with path.open(newline="") as stream:
        rows = list(csv.DictReader(stream))
    unique_pairs = {r["pair"] for r in rows}
    if len(rows) < 5 or len(unique_pairs) != len(rows):
        raise ValueError("Cada cenário exige pelo menos cinco pares medidos, sem repetição.")
    gains = []
    regressions = {"p99_ms": [], "throughput": [], "boot_s": []}
    for row in rows:
        for metric, deltas in regressions.items():
            values = row[f"a_{metric}"], row[f"b_{metric}"]
            if values == ("", "") and metric != "p99_ms":
                continue
            a, b = map(float, values)
            if any(not math.isfinite(x) or x <= 0 for x in (a, b)):
                raise ValueError(f"{metric}: deixe indisponibilidade em branco e registre o motivo.")
            deltas.append(100 * ((b / a) - 1) * (-1 if metric == "throughput" else 1))
        gains.append(-regressions["p99_ms"][-1])
    if any(deltas and len(deltas) != len(rows) for deltas in regressions.values()):
        raise ValueError("Uma métrica medida precisa dos mesmos pares em toda a série.")
    p99_gain = median(gains)
    direction = sum(gain > 0 for gain in gains)
    medians = {metric: median(values) for metric, values in regressions.items() if values}
    return {
        "pairs": len(rows), "p99_gain_percent": p99_gain, "consistent_pairs": direction,
        "regression_percent": medians,
        "frame_gate": p99_gain >= minimum and p99_gain > noise and direction >= math.ceil(len(rows) * .8),
        "investigate": sorted(key for key, value in medians.items() if value > (2 if key == "p99_ms" else 3)),
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("csv", type=Path)
    parser.add_argument("--noise-percent", type=float, required=True)
    args = parser.parse_args()
    result = evaluate(args.csv, noise=args.noise_percent)
    print(json.dumps(result, indent=2))
    raise SystemExit(0 if result["frame_gate"] and not result["investigate"] else 1)
