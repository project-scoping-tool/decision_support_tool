#!/usr/bin/env python3
"""
Downloads RTC Washoe bike facility line geometries and writes
assets/data/washoe_county_bike_lanes.json.

Source: RTC Washoe Open Data, "Bicycle_Facilities" layer (ArcGIS Online
item 2795d6beb2034f618cfd74e3ba63fa1e, layer id 0 on
services1.arcgis.com/.../Bicycle_Facilities/FeatureServer) -- the same
item bike-lanes-washoe.toml's `url` field links to via the RTC Washoe hub
app. Unlike Clark County's two separate bike-lane/shared-use-path
layers, this is a single layer whose "Field" attribute classifies each
segment into one of three categories:

    "On-Road Bike Facility"  -> kind "bike_lane"       (195 of 300 segments)
    "Separated Bike Path"    -> kind "shared_use_path"  (73 of 300 segments)
    "Planned Bike Facility"  -> excluded                (32 of 300 segments)

"Planned Bike Facility" segments are dropped: the question asks how many
bike lanes/shared use paths ARE in the area, and Clark County's two
source layers only ever contained built facilities, so counting
not-yet-built ones would not be a like-for-like answer.

Usage:
    python3 download_bike_lanes_data_washoe.py
"""

import json
import os
import requests

LAYER_URL = (
    "https://services1.arcgis.com/snfDNSrRKzTzlDky/arcgis/rest/services/"
    "Bicycle_Facilities/FeatureServer/0"
)

FIELD_TO_KIND = {
    "On-Road Bike Facility": "bike_lane",
    "Separated Bike Path": "shared_use_path",
    # "Planned Bike Facility" intentionally omitted -- not yet built.
}

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
OUT_PATH = os.path.join(SCRIPT_DIR, "assets", "data", "washoe_county_bike_lanes.json")


def query_all_lines(layer_url):
    all_features = []
    offset = 0
    page_size = 1000
    while True:
        params = {
            "f": "json",
            "where": "1=1",
            "outFields": "Field",
            "returnGeometry": "true",
            "outSR": "4326",
            "resultOffset": offset,
            "resultRecordCount": page_size,
        }
        r = requests.get(f"{layer_url.rstrip('/')}/query", params=params, timeout=60)
        r.raise_for_status()
        data = r.json()
        if "error" in data:
            raise Exception(f"ArcGIS error: {data['error']}")
        feats = data.get("features", [])
        all_features.extend(feats)
        print(f"  Got {len(feats)} (total {len(all_features)})")
        if len(feats) < page_size:
            break
        offset += page_size
    return all_features


def _round_paths(paths):
    # Same 6-decimal-place rounding process_bike_lanes_data.py applies to
    # Clark County's bike lane dataset -- far finer than the 0.25-mile
    # buffer this is tested against, pure bundle-size waste otherwise.
    return [[[round(x, 6), round(y, 6)] for x, y in path] for path in paths]


def main():
    raw_features = query_all_lines(LAYER_URL)

    out_features = []
    skipped_planned = 0
    for f in raw_features:
        geom = f.get("geometry")
        if not geom or "paths" not in geom or not geom["paths"]:
            continue
        field_value = f.get("attributes", {}).get("Field")
        kind = FIELD_TO_KIND.get(field_value)
        if kind is None:
            skipped_planned += 1
            continue
        out_features.append({"kind": kind, "paths": _round_paths(geom["paths"])})

    print(f"Writing {len(out_features)} line features (skipped {skipped_planned} planned/unmapped)...")
    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    with open(OUT_PATH, "w") as fh:
        json.dump({"features": out_features}, fh, separators=(",", ":"))

    size_kb = os.path.getsize(OUT_PATH) / 1024
    print(f"Written -> {OUT_PATH} ({size_kb:.0f} KB)")


if __name__ == "__main__":
    main()
