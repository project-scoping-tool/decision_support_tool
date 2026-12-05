#!/usr/bin/env python3
"""
Downloads the road-segment "Level of Comfort" classification used by
S2-Q2 (`comfort-level`, `comfort-level-washoe`) and writes
assets/data/comfort_level.json.

Two independent sources, combined into one dataset (the app matches
purely by geometry, same as the crash questions do across their Clark/
Washoe county split — the question's TOML variant only changes which
answer *text* a level number maps to, not the geometry lookup):

  RTC Washoe (BLTS):
    Public FeatureServer layer, queried live and filtered to
    Class IN ('Arterial', 'Collector') to match the question text
    ("closest collector or arterial roadway") and exclude Local/Access/
    Frontage roads:
      https://services1.arcgis.com/snfDNSrRKzTzlDky/arcgis/rest/services/
      Active_Transportation_Data_WFL1/FeatureServer/1
    Field `Level_` holds BLTS1..BLTS4; we store just the trailing digit.

  RTC Southern Nevada (Level of Comfort):
    Not a standalone FeatureServer — the data is embedded directly in the
    "LOC SNV" Instant Atlas webmap's own JSON (its related-items API
    exposes no separate operational layer, and attempts to find one
    elsewhere turned up nothing — see data_processing/S2Q2_comfort_level
    /README.md for what was ruled out). Fetched via the webmap item's own
    `data` endpoint (a plain `requests.get`, ~10.7 MB — well within a
    normal download, it was only a fetch-tool-side cap that made this
    look inaccessible during initial investigation):
      https://rtcsnv.maps.arcgis.com/sharing/rest/content/items/
      55a91395767f47cbb8d549bfbbeca5cf/data?f=json
    The webmap defines 4 "Level of Comfort" operational layers that are
    actually duplicates of the same 2,459-feature set (one per legend
    swatch) — we only need the first. Field `EXLTS_5Fin` holds the level
    (1-4) directly as an integer. Geometry is Web Mercator (EPSG:3857)
    and is reprojected to lon/lat here (no `outSR` parameter available
    for inline webmap data, unlike a live FeatureServer query).

Usage:
    python3 download_comfort_level_data.py
"""

import json
import math
import os
import time

import requests

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
OUT_PATH = os.path.join(SCRIPT_DIR, "assets", "data", "comfort_level.json")

WASHOE_LAYER_URL = (
    "https://services1.arcgis.com/snfDNSrRKzTzlDky/arcgis/rest/services/"
    "Active_Transportation_Data_WFL1/FeatureServer/1"
)
SNV_WEBMAP_ITEM_ID = "55a91395767f47cbb8d549bfbbeca5cf"
SNV_WEBMAP_DATA_URL = (
    f"https://rtcsnv.maps.arcgis.com/sharing/rest/content/items/"
    f"{SNV_WEBMAP_ITEM_ID}/data"
)


def web_mercator_to_lonlat(x, y):
    """EPSG:3857 -> EPSG:4326, the standard spherical inverse projection."""
    lon = x / 20037508.34 * 180.0
    lat = 180.0 / math.pi * (
        2.0 * math.atan(math.exp(y / 20037508.34 * math.pi)) - math.pi / 2.0
    )
    return lon, lat


def download_washoe():
    print("Downloading RTC Washoe BLTS (Class IN Arterial/Collector)...")
    out_features = []
    offset = 0
    page_size = 1000
    while True:
        params = {
            "f": "json",
            "where": "Class IN ('Arterial', 'Collector')",
            "outFields": "StreetName,Level_",
            "returnGeometry": "true",
            "outSR": "4326",
            "resultOffset": offset,
            "resultRecordCount": page_size,
        }
        r = requests.get(f"{WASHOE_LAYER_URL}/query", params=params, timeout=60)
        r.raise_for_status()
        data = r.json()
        if "error" in data:
            raise Exception(f"ArcGIS error: {data['error']}")
        feats = data.get("features", [])
        for f in feats:
            attrs = f.get("attributes", {})
            geom = f.get("geometry")
            level_str = attrs.get("Level_") or ""
            digits = "".join(c for c in level_str if c.isdigit())
            if not digits or not geom or not geom.get("paths"):
                continue
            out_features.append(
                {
                    "street": (attrs.get("StreetName") or "").strip(),
                    "level": int(digits),
                    "paths": geom["paths"],
                }
            )
        print(f"  Got {len(feats)} (total matched so far: {len(out_features)})")
        if len(feats) < page_size:
            break
        offset += page_size
    print(f"Washoe: {len(out_features)} road segments")
    return out_features


def download_snv():
    print("Downloading RTC Southern Nevada Level of Comfort (webmap data)...")
    t0 = time.time()
    r = requests.get(SNV_WEBMAP_DATA_URL, params={"f": "json"}, timeout=120)
    r.raise_for_status()
    webmap = r.json()
    print(f"  Fetched webmap JSON in {time.time() - t0:.1f}s ({len(r.content) / 1024:.0f} KB)")

    layers = webmap.get("operationalLayers", [])
    loc_layers = [l for l in layers if l.get("title") == "Level of Comfort"]
    if not loc_layers:
        raise Exception("No 'Level of Comfort' operational layer found in webmap")

    # All 4 "Level of Comfort" layers carry the same full feature set (one
    # per legend swatch) -- only the first is needed.
    sub_layers = loc_layers[0].get("featureCollection", {}).get("layers", [])
    if not sub_layers:
        raise Exception("Level of Comfort layer has no featureCollection.layers")
    raw_features = sub_layers[0].get("featureSet", {}).get("features", [])

    out_features = []
    for f in raw_features:
        attrs = f.get("attributes", {})
        geom = f.get("geometry", {})
        level = attrs.get("EXLTS_5Fin")
        raw_paths = geom.get("paths")
        if level is None or not raw_paths:
            continue
        reproj_paths = [
            [list(web_mercator_to_lonlat(x, y)) for x, y in path]
            for path in raw_paths
        ]
        out_features.append(
            {
                "street": (attrs.get("STREET") or "").strip(),
                "level": int(level),
                "paths": reproj_paths,
            }
        )
    print(f"SNV: {len(out_features)} road segments")
    return out_features


def main():
    features = download_washoe() + download_snv()

    print(f"Writing {len(features)} total road segments...")
    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    with open(OUT_PATH, "w") as fh:
        json.dump({"features": features}, fh, separators=(",", ":"))

    size_kb = os.path.getsize(OUT_PATH) / 1024
    print(f"Written -> {OUT_PATH} ({size_kb:.0f} KB)")


if __name__ == "__main__":
    main()
