#!/usr/bin/env python3
"""
Rounds coordinates in the raw comfort-level download to 6 decimal places
(~0.11 m at this latitude — far finer than anything the app's matching
logic needs) to shrink the bundled asset, since ArcGIS/webmap JSON
serializes full float64 precision by default, which is pure bundle-size
waste here. Mirrors data_processing/Q11_bike_lanes/process_bike_lanes_data.py.

Usage:
    python3 process_comfort_level_data.py
"""

import json
import os

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
IN_PATH = os.path.join(SCRIPT_DIR, "assets", "data", "comfort_level.json")
OUT_PATH = IN_PATH  # round in place


def main():
    with open(IN_PATH) as f:
        data = json.load(f)

    before_kb = os.path.getsize(IN_PATH) / 1024

    for feat in data["features"]:
        feat["paths"] = [
            [[round(x, 6), round(y, 6)] for x, y in path] for path in feat["paths"]
        ]

    with open(OUT_PATH, "w") as f:
        json.dump(data, f, separators=(",", ":"))

    after_kb = os.path.getsize(OUT_PATH) / 1024
    print(f"{len(data['features'])} features, {before_kb:.0f} KB -> {after_kb:.0f} KB")


if __name__ == "__main__":
    main()
