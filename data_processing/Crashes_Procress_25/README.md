# Crash Data Merge (2019–2025)

This directory contains scripts for converting the 2025 statewide pedestrian/bicyclist crash dataset and merging it with the existing 2019–2024 crash datasets (from `../Crashes_Procress_24`).

The scripts produce updated crash datasets covering **2019–2025** while preserving the same schema used by the previous datasets. These files are intended for use in the Infrastructure for Healthy Living Project Scoping Tool (PST) and ArcGIS Online applications.

---

## Files

| File | Description |
|------|-------------|
| `1 Year Statewide Crash Data 2025 BikePed.gdb.zip` | Official NDOT 2025 bike/ped crash geodatabase (source of truth for this year). |
| `1 Year Statewide Bike Ped Crash Data 2025.xlsx` | Same 2025 dataset as an Excel export (field names truncated to 10 characters, a `.dbf`/shapefile convention); not used by the scripts, kept for reference only. |
| `convert_2025_bikeped.py` | Extracts the 2025 geodatabase and exports it to a flat CSV with `Longitude`/`Latitude`, mirroring `Crashes_Procress_24/convert_2024_bikeped.py`. |
| `merge_crashes_2019_2025.py` | Merges the 2019–2024 crash datasets with the processed 2025 dataset, mirroring `Crashes_Procress_24/merge_crashes_2019_2024.py`. |
| `crashes_bicyclist_19_24.csv` | Existing bicyclist crash dataset (2019–2024), copied from `Crashes_Procress_24`. |
| `crashes_pedestrian_19_24.csv` | Existing pedestrian crash dataset (2019–2024), copied from `Crashes_Procress_24`. |
| `2025_BikePed_Crash_Data_ArcGISOnline.csv` | Processed 2025 crash dataset generated from the official NDOT geodatabase. |
| `crashes_bicyclist_19_25.csv` | Output bicyclist crash dataset (2019–2025). |
| `crashes_pedestrian_19_25.csv` | Output pedestrian crash dataset (2019–2025). |

---

## Requirements

- Python 3.10+
- pandas
- pyproj
- geopandas (with the `pyogrio` engine; no separate `fiona` install needed)

Install dependencies if needed:

```bash
pip install pandas pyproj geopandas pyogrio
```

---

## Processing Steps

### 1. Convert the 2025 geodatabase (`convert_2025_bikeped.py`)

1. Extracts `1 Year Statewide Crash Data 2025 BikePed.gdb.zip`.
2. Reads the `StatewideBikePedCrashData` point layer (1,434 records, already in **NAD 1983 (2011) UTM Zone 11N (EPSG:26911)** this year).
3. Reprojects to WGS84 (EPSG:4326) and adds `Longitude`/`Latitude` columns — same output shape as `Crashes_Procress_24`'s `2024_BikePed_Crash_Data_ArcGISOnline.csv`, so `merge_crashes_2019_2025.py` can reproject it back to EPSG:26911 the same way the 2024 merge script did.
4. Writes `2025_BikePed_Crash_Data_ArcGISOnline.csv`.

Like `2024 BikePed Crash Data.zip`, this geodatabase is **already pre-filtered to bike/ped-involved crashes only** (unlike the original 2019–2023 source, which was the full statewide all-crash dataset and required joining against a `Persons Involved` sheet to find bike/ped crashes). So the 2025 data, like the 2024 data, can be split directly using its own `FirstHarmfulEventDesc` / `PedestrianInvolved` fields.

### 2. Merge with 2019–2024 (`merge_crashes_2019_2025.py`)

1. Loads `crashes_bicyclist_19_24.csv` and `crashes_pedestrian_19_24.csv`.
2. Loads `2025_BikePed_Crash_Data_ArcGISOnline.csv`.
3. Converts the 2025 `Longitude`/`Latitude` (WGS84) to `X`/`Y` (NAD83(2011) UTM Zone 11N / EPSG:26911), matching the coordinate style of the existing datasets.
4. Extracts bicyclist crashes where `FirstHarmfulEventDesc` is **Pedal Cyclist** (195 records).
5. Extracts pedestrian crashes where `PedestrianInvolved = YES`, excluding Pedal Cyclist records so the two outputs stay disjoint (1,031 records).
6. Appends the extracted 2025 records to the corresponding 2019–2024 datasets.
7. Removes duplicate crashes based on `CrashNum` (3 exact-duplicate `CrashNum` rows existed within the raw 2025 data itself; both copies were identical, so de-duplication is lossless).
8. Preserves the original column order and schema.
9. Writes the merged datasets to new CSV files.

---

## Output Files

```
crashes_bicyclist_19_25.csv   (2,735 rows: 2,540 from 2019–2024 + 195 new in 2025)
crashes_pedestrian_19_25.csv  (7,011 rows: 5,983 from 2019–2024 + 1,031 new in 2025)
```

All `X`/`Y` nulls in the output (76 bicyclist rows, 163 pedestrian rows) are inherited from the existing 2019–2024 data — every 2025 record has valid coordinates.

These datasets maintain the same structure as the 2019–2024 files, making them directly compatible with existing ArcGIS Online layers, Experience Builder widgets, and downstream processing workflows (including `PedestrianCrashDrawingService`/`BicycleCrashDrawingService` in the Flutter app and Test OSM's crash density comparison, both of which currently load the 2019–2024 CSVs from `flutter/decision_support_tool/assets/data/`).

---

## Running the Scripts

```bash
python convert_2025_bikeped.py
python merge_crashes_2019_2025.py
```

---

## Notes

- The scripts do **not** modify the original input files.
- Duplicate crashes are identified using the `CrashNum` field.
- The output datasets preserve the same coordinate system and schema as the existing 2019–2024 crash datasets.
- These outputs have **not** been copied into `flutter/decision_support_tool/assets/data/` (or Test OSM's data folders) — that's a separate step, since it affects the live app/tool.

---

## Workflow

```
2019–2024 Bicyclist CSV  ──┐
                           │
2019–2024 Pedestrian CSV ──┼──► merge_crashes_2019_2025.py
                           │
2025 Processed Crash CSV ──┘
     ▲
     │
2025 BikePed .gdb.zip ──► convert_2025_bikeped.py
                                   │
                                   ▼
                  ┌─────────────────────────────┐
                  │ crashes_bicyclist_19_25.csv │
                  │ crashes_pedestrian_19_25.csv│
                  └─────────────────────────────┘
```
