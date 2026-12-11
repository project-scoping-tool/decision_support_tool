#!/usr/bin/env python3
"""
Downloads RTC Washoe bus stop point locations and writes
assets/data/washoe_county_bus_stops.json.

Source: RTC Washoe Open Data, "RTC Bus Routes and Stops" item's "bus
stops" sublayer (ArcGIS Online item 59fed1e33fd741989696ea752e348afd,
layer id 0 on services1.arcgis.com/.../RTC_Bus_Routes_and_Stops/
FeatureServer) -- a GTFS-style stops layer; its stop_lat/stop_lon fields
are used directly rather than the reprojected point geometry, same idea
as Clark County's stop-name field fallback list.

Usage:
    python3 download_bus_stops_data_washoe.py
"""

import json
import os
import requests

LAYER_URL = (
    "https://services1.arcgis.com/snfDNSrRKzTzlDky/arcgis/rest/services/"
    "RTC_Bus_Routes_and_Stops/FeatureServer/0"
)

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
OUT_PATH = os.path.join(SCRIPT_DIR, "assets", "data", "washoe_county_bus_stops.json")


def query_all_points(layer_url):
    all_features = []
    offset = 0
    page_size = 1000
    while True:
        params = {
            "f": "json",
            "where": "1=1",
            "outFields": "stop_name,stop_lat,stop_lon",
            "returnGeometry": "false",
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
        attrs = f.get("attributes", {})
        lon = attrs.get("stop_lon")
        lat = attrs.get("stop_lat")
        if lon is None or lat is None:
            continue
        out_features.append(
            {"lon": lon, "lat": lat, "name": attrs.get("stop_name") or "Bus Stop"}
        )

    print(f"Writing {len(out_features)} bus stop points...")
    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    with open(OUT_PATH, "w") as fh:
        json.dump({"features": out_features}, fh, separators=(",", ":"))

    size_kb = os.path.getsize(OUT_PATH) / 1024
    print(f"Written -> {OUT_PATH} ({size_kb:.0f} KB)")


if __name__ == "__main__":
    main()
