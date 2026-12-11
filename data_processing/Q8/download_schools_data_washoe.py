#!/usr/bin/env python3
"""
Downloads Washoe County school point locations and writes
assets/data/washoe_county_schools.json.

Source: Washoe County GIS Open Data, "Schools" layer (ArcGIS Online item
810b04e0f9134a76bdc1c9e5ffb86f98, layer id 134 on the county's own
OpenData/OpenData FeatureServer) -- the same item schools-washoe.toml's
`url` field already links to:
https://explore-washoe.opendata.arcgis.com/datasets/810b04e0f9134a76bdc1c9e5ffb86f98_134

Unlike Clark County's "CCSD Campuses" layer (polygon campus footprints),
Washoe's Schools layer is point geometry -- there is no equivalent
building-footprint layer. SchoolsQueryService was extended to count
point features via haversine distance alongside ring-polygon features
via distanceMilesToPolygon, so this intentionally different geometry
type doesn't need to be forced into a ring shape.

Usage:
    python3 download_schools_data_washoe.py
"""

import json
import os
import requests

LAYER_URL = (
    "https://wcgisweb.washoecounty.us/arcgis/rest/services/"
    "OpenData/OpenData/FeatureServer/134"
)

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
OUT_PATH = os.path.join(SCRIPT_DIR, "assets", "data", "washoe_county_schools.json")


def query_all_points(layer_url):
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


def main():
    raw_features = query_all_points(LAYER_URL)

    out_features = []
    for f in raw_features:
        geom = f.get("geometry")
        if not geom or "x" not in geom or "y" not in geom:
            continue
        attrs = f.get("attributes", {})
        out_features.append(
            {
                "lon": geom["x"],
                "lat": geom["y"],
                "name": attrs.get("NAME") or "School",
            }
        )

    print(f"Writing {len(out_features)} school points...")
    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    with open(OUT_PATH, "w") as fh:
        json.dump({"features": out_features}, fh, separators=(",", ":"))

    size_kb = os.path.getsize(OUT_PATH) / 1024
    print(f"Written -> {OUT_PATH} ({size_kb:.0f} KB)")


if __name__ == "__main__":
    main()
