#!/usr/bin/env python3
"""Summarise Star Drifter flight telemetry from logcat.

Usage: adb logcat -d | tools/analyze_flight.py      (or pass a saved log file)
Only the last session (after the last 'restart' event) is analysed unless --all.
"""
import math, re, sys
from collections import Counter

KV = re.compile(r"(\w+)=([-\w.+]+)")

def parse(lines):
    frames, events = [], []
    for line in lines:
        if "SDLOG " in line:
            frames.append({k: float(v) for k, v in KV.findall(line.split("SDLOG ", 1)[1])})
        elif "SDEV " in line:
            body = line.split("SDEV ", 1)[1].strip()
            t = float(body.split()[0][2:])
            events.append((t, body.split(" ", 1)[1] if " " in body else ""))
    return frames, events

def pct(n, d): return 100.0 * n / d if d else 0.0

def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    lines = open(args[0]).readlines() if args else sys.stdin.readlines()
    frames, events = parse(lines)
    if "--all" not in sys.argv:
        starts = [i for i, l in enumerate(lines) if "SDEV" in l and "restart" in l]
        if starts:
            frames, events = parse(lines[starts[-1]:])
    if not frames:
        sys.exit("keine SDLOG-Zeilen gefunden")
    active = [f for f in frames if not f["standby"] and not f["cal"]]
    n = len(active) or 1
    speed = [math.hypot(f["vx"], f["vz"]) for f in active]
    tilt = [math.hypot(f["tx"], f["ty"]) for f in active]
    print(f"Dauer {frames[-1]['t'] - frames[0]['t']:.0f} s, aktiv {len(active) * 0.1:.0f} s")
    print(f"Tempo: Ø {sum(speed)/n:.2f}  max {max(speed, default=0):.2f} m/s,  am Limit (≥5.9) {pct(sum(s >= 5.9 for s in speed), n):.0f} %")
    print(f"Neigung: Ø {sum(tilt)/n:.2f},  Totzone (<0.05) {pct(sum(t < 0.05 for t in tilt), n):.0f} %,  voll (≥0.95) {pct(sum(t >= 0.95 for t in tilt), n):.0f} %")
    hist = Counter(min(int(t * 5), 4) for t in tilt)
    print("  Verteilung " + "  ".join(f"{i*20}-{i*20+20}%:{pct(hist[i], n):.0f}%" for i in range(5)))
    print(f"Roh-Neigung: roll ±{max((abs(f['roll']) for f in active), default=0):.0f}°, pitch ±{max((abs(f['pitch']) for f in active), default=0):.0f}° (max)")
    print(f"Düsen überlastet (load>1.1): {pct(sum(f['load'] > 1.1 for f in active), n):.0f} %,  volles Wenden {pct(sum(f['full'] for f in active), n):.0f} %,  Bremse {pct(sum(f['brake'] for f in active), n):.0f} %")
    # Angle between nose and velocity while moving: how much side drift is used.
    drift = []
    for f in active:
        v = math.hypot(f["vx"], f["vz"])
        if v > 1.0:
            nose = math.radians(f["head"])
            vel = math.atan2(-f["vx"], -f["vz"])
            drift.append(abs(math.degrees(math.remainder(vel - nose, math.tau))))
    if drift:
        side = sum(30 <= d <= 150 for d in drift)
        back = sum(d > 150 for d in drift)
        print(f"Driftwinkel (Bug vs. Flugrichtung, v>1): vorwärts {pct(len(drift)-side-back, len(drift)):.0f} %, seitlich {pct(side, len(drift)):.0f} %, rückwärts {pct(back, len(drift)):.0f} %")
    flips = sum(1 for a, b in zip(active, active[1:]) if (a["tx"] * b["tx"] < 0 and abs(a["tx"] - b["tx"]) > 0.4) or (a["ty"] * b["ty"] < 0 and abs(a["ty"] - b["ty"]) > 0.4))
    print(f"Harte Gegenlenker (Vorzeichenwechsel >0.4): {flips}  ({flips / max(1, len(active) * 0.1) * 60:.1f}/min)")
    print("\nEreignisse:")
    for t, e in events:
        print(f"  {t:7.2f}  {e}")

main()
