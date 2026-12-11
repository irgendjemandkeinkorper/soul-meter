"""Splits a #603 control report's frames (populated_field_benchmark.gd --planner-variant none) by
what each frame carried, and prints frame-interval statistics per kind.

  python3 frames.py control-unpaced.json control-paced.json

Kinds: "action" frames carry the party's call (yield or guard), with any enemy turns it resolved
inline; "enemy" frames resolved at least one paced enemy turn and no party call; "idle" frames
resolved neither.
"""
import json
import sys


def percentile(values, fraction):
    if not values:
        return None
    ordered = sorted(values)
    rank = fraction * (len(ordered) - 1)
    low = int(rank)
    high = min(low + 1, len(ordered) - 1)
    return ordered[low] + (ordered[high] - ordered[low]) * (rank - low)


def summary(values):
    if not values:
        return {"count": 0}
    return {
        "count": len(values),
        "p50": round(percentile(values, 0.50), 2),
        "p95": round(percentile(values, 0.95), 2),
        "max": round(max(values), 2),
    }


def split(path):
    report = json.load(open(path))
    raw = report["raw"]
    kinds = {"action": [], "enemy": [], "idle": []}
    for row, interval in zip(raw["frames"], raw["frame_interval_ms"]):
        if row.get("ally_action"):
            kinds["action"].append(interval)
        elif int(row.get("decisions", 0)) > 0:
            kinds["enemy"].append(interval)
        else:
            kinds["idle"].append(interval)
    every = raw["frame_interval_ms"]
    return {
        "file": path.split("/")[-1],
        "budget_ms": report.get("scenario", {}).get("enemy_turn_budget_ms"),
        "decisions": len(raw.get("d9_event_decision_ms", [])),
        "all": summary(every),
        "frames_over_16_67_ms": sum(1 for value in every if value > 16.67),
        **{kind: summary(values) for kind, values in kinds.items()},
    }


if __name__ == "__main__":
    for argument in sys.argv[1:]:
        print(json.dumps(split(argument)))
