#!/usr/bin/env python3
"""
Downloads Washoe County park polygons and writes
assets/data/washoe_county_parks.json.

Source: Washoe County GIS Open Data, "Parks" layer (ArcGIS Online item
3e28c14fca6c495d8cc674089643e6d8, layer id 6 on the county's own
OpenData/OpenData FeatureServer) -- the same item public-parks-washoe.toml's
`url` field already links to:
https://explore-washoe.opendata.arcgis.com/datasets/3e28c14fca6c495d8cc674089643e6d8_6

Unlike Clark County's 6 per-jurisdiction park layers (ParksQueryService
picks whichever single layer returns the highest count), Washoe only has
one county-wide Parks layer -- all features here share layerId 6, so the
existing "best layer by count" logic picks this one layer unchanged (it's
the only entry in the map).

Usage:
    python3 download_parks_data_washoe.py
"""

import json
import os
import requests

LAYER_URL = (
    "https://wcgisweb.washoecounty.us/arcgis/rest/services/"
    "OpenData/OpenData/FeatureServer/6"
)
LAYER_ID = 6
LAYER_NAME = "Washoe County Parks"

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
OUT_PATH = os.path.join(SCRIPT_DIR, "assets", "data", "washoe_county_parks.json")


def query_all_polygons(layer_url):
    all_features = []
    offset = 0
    page_size = 1000
    while True:
        params = {
            "f": "json",
            "where": "1=1",
            "outFields": "NAME",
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


def _round_rings(rings):
    # ArcGIS serializes full float64 precision by default. 6 decimal
    # places (~0.11m at this latitude) is far finer than the 0.5-mile
    # buffer this data is tested against -- same rounding
    # process_bike_lanes_data.py applies to Clark County's bike lane
    # dataset, for the same bundle-size reason.
    return [[[round(x, 6), round(y, 6)] for x, y in ring] for ring in rings]


def main():
    raw_features = query_all_polygons(LAYER_URL)

    out_features = []
    for f in raw_features:
        geom = f.get("geometry")
        if not geom or "rings" not in geom or not geom["rings"]:
            continue
        attrs = f.get("attributes", {})
        out_features.append(
            {
                "layerId": LAYER_ID,
                "layerName": LAYER_NAME,
                "name": attrs.get("NAME") or "Park",
                "rings": _round_rings(geom["rings"]),
            }
        )

    print(f"Writing {len(out_features)} park polygons...")
    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    with open(OUT_PATH, "w") as fh:
        json.dump({"features": out_features}, fh, separators=(",", ":"))

    size_kb = os.path.getsize(OUT_PATH) / 1024
    print(f"Written -> {OUT_PATH} ({size_kb:.0f} KB)")


if __name__ == "__main__":
    main()
