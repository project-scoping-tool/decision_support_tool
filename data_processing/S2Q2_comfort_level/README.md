# S2-Q2 — Comfort Level

PST question: *"What is the level of comfort on the closest collector or
arterial roadway segment(s)?"* (`comfort-level`, `comfort-level-washoe`).

## Original data source

Two independent, jurisdiction-specific sources, combined into one local
dataset — the app matches purely by road geometry, the same way the
crash questions (Q4/Q5) already combine Clark + Washoe county data into
one file; only the final answer *text* ("Level 4" vs "BLTS-4") differs
per jurisdiction's TOML, not the geometry lookup.

**RTC Washoe (BLTS — Bike Level of Traffic Stress):** a public, no-auth
FeatureServer layer:

```
https://services1.arcgis.com/snfDNSrRKzTzlDky/arcgis/rest/services/Active_Transportation_Data_WFL1/FeatureServer/1
```

Field `Level_` holds `BLTS1`..`BLTS4`. Field `Class` holds the road
functional classification (`Arterial`, `Collector`, `LOCAL`, `ACCESS`,
`FRONTAGE`, blank) — filtered to `Class IN ('Arterial', 'Collector')` to
match "closest collector or arterial roadway" and exclude local streets.

**RTC Southern Nevada (Level of Comfort):** *not* a standalone
FeatureServer. The public "LOC SNV" Instant Atlas app
(`rtcsnv.maps.arcgis.com/apps/instant/atlas/...?webmap=55a91395767f47cbb8d549bfbbeca5cf`)
has no FeatureServer/MapServer registered as a related AGOL item — its
`relatedItems`/`groups` APIs come back empty, and a web search for a
standalone RTC SNV open-data "Level of Comfort"/LTS layer found nothing.
The data turned out to be embedded directly in the webmap's own JSON
(fetched via the item's `data` endpoint, ~10.7 MB — a normal download;
it only looked inaccessible because the AI-agent fetch tool used during
initial investigation has a 10 MB response cap). The webmap defines 4
"Level of Comfort" operational layers, one per legend color, that are
actually duplicates of the same 2,459-feature set — only the first is
read. Field `EXLTS_5Fin` holds the level (1-4) directly, already
restricted to collector/arterial-type roads (no separate class filter
needed — this layer doesn't carry a road-class field, unlike Washoe's).
Geometry is Web Mercator (EPSG:3857) and is reprojected to lon/lat in the
download script (no `outSR` option is available for inline webmap data,
unlike a live FeatureServer query).

## How the data is downloaded

`download_comfort_level_data.py` queries the Washoe FeatureServer
(paginated, `outSR=4326`) and fetches the SNV webmap JSON in one run,
normalizing both into the same shape (`street`, `level` 1-4, `paths`).

## How it is processed

`process_comfort_level_data.py` rounds every coordinate to 6 decimal
places (~0.11 m at this latitude), shrinking the bundled file from
~6.8 MB to ~4.5 MB with no effect on matching accuracy.

## Output dataset

`assets/data/comfort_level.json`:

```json
{"features": [
  {"street": "Old US-395", "level": 1, "paths": [[[lon,lat], ...]]},
  {"street": "Winterwood Blvd", "level": 4, "paths": [...]},
  ...
]}
```

5,322 road segments total (2,863 Washoe + 2,459 SNV).

## How to rerun/update

```bash
cd data_processing/S2Q2_comfort_level
python3 download_comfort_level_data.py
python3 process_comfort_level_data.py
cp assets/data/comfort_level.json \
   ../../flutter/decision_support_tool/assets/data/comfort_level.json
```

## Which Flutter code uses it

- `lib/services/comfort_level_drawing_service.dart` — finds every road
  segment that intersects the drawn project polygon (falling back to the
  single nearest segment if none intersect, per the question's own
  instructions), averages their `level` values, rounds .5-up, clamped to
  1-4.
- `lib/services/comfort_level_answer_matcher.dart` — maps the rounded
  level (an int, 1-4) back to whichever answer text the active
  jurisdiction's TOML uses ("Level 4" or "BLTS-4") by matching the
  trailing digit — jurisdiction-agnostic, data-driven from
  `questionInfo.answers`, not a hardcoded string table (the same fix
  applied earlier to the pedestrian/bicycle crash questions, for the
  same reason: a hardcoded label table silently breaks the moment either
  TOML's wording changes).
- `lib/ui/comfort_level_drawing_widget.dart` / `comfort_level_map_widget.dart`
  — polygon-drawing UI and results map, matching the other auto-fill
  questions' pattern.
- Geocoding still goes through `lib/services/geocoding_service.dart`
  (external API — see `/data_processing/README.md`).
