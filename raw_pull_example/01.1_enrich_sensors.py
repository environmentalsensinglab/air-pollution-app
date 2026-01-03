# ─── IMPORTS ──────────────────────────────────────────────────────────────────

# === Standard Library ===
import ast
import json
import os
import pickle
import tempfile
import traceback
from datetime import datetime
from multiprocessing import Pool, freeze_support
from pathlib import Path
from collections import Counter, OrderedDict  # ← Moved OrderedDict here
import re
import warnings
from functools import lru_cache, partial

# === Third-Party Libraries ===
import geopandas as gpd
import numpy as np
import pandas as pd
import psutil
from pyproj import Geod, Transformer
import pyproj
from tqdm import tqdm

# === Shapely Geometry and Spatial Index ===
from shapely.geometry import Point, Polygon, mapping, shape, box
from shapely.geometry.base import BaseGeometry
from shapely.strtree import STRtree
from shapely.wkt import loads as wkt_loads
from shapely.ops import transform
from shapely import wkt

# === Raster / CropScape Enrichment ===
import rasterio
from rasterio.mask import mask
from rasterio.windows import Window
from sklearn.neighbors import BallTree

freeze_support()

# Global handle for bulk CropScape raster sampling
ds_global = None

# ─── CONFIGURATION ─────────────────────────────────────────────────────────────

# === Global Mode Flag ===
    # This controls whether the script runs in TEST mode (limited data, temporary output)
    # or FULL mode (entire dataset, real output directory).

    # 🔧 INSTRUCTIONS:
    # - Use TEST mode (IS_TEST_MODE = True) to debug or run a quick dry run.
    # - Use FULL mode (IS_TEST_MODE = False) when you're ready for the full pipeline.

    # ✅ Choose ONE of the following:
#IS_TEST_MODE = True   # 🔬 TEST MODE: small subset, temporary paths
IS_TEST_MODE = False  # 🚀 FULL MODE: full dataset, final output paths

# === Sensor File ===
SENSOR_FILE = Path(__file__).parent / "los_angeles_sensor_locations_2020_2025_enriched_cropscape_PRE_IDW_1.csv"

# === Root Output Directories ===
OUT_DIR        = Path(r"C:\Users\idosc\OneDrive\University\Phd\02_Los_angeles_raw_data")
OUT_DIR_TESTS  = OUT_DIR / "tests"

# === Grid Parameters ===
STEP_100 = 100  # Grid spacing: 100 m
STEP_custom   = 250    # Custom grid spacing
# Toggle the 100 m CropScape pass on or off:
DO_100M_CROPSCAPE    = False             # ← set to True to run the 100 m enrichment

# === Spatial Bounding Box (Seattle area) ===
NW_LAT, NW_LNG = 34.327853, -118.616739
SE_LAT, SE_LNG = 33.462713, -117.144579

# === Year Range ===
year_start = 2020 # Start year for sensor data
year_end   = 2024 # End year for sensor data
year_range = range(year_start, year_end + 1)

# === Parallel Processing ===
NUM_CORES = 6  # Adjust for your system
MEMORY_LIMIT_PCT = 85  # Memory limit for parallel processing (in percent)

def enforce_ram_limit():
    """Evict oldest cache entries if RAM usage exceeds MEMORY_LIMIT_PCT."""
    global loaded_chunks  # Ensure we're modifying the cache

    mem_info = psutil.virtual_memory()
    ram_usage_pct = mem_info.percent  # Get RAM usage percentage

    if ram_usage_pct >= MEMORY_LIMIT_PCT and loaded_chunks:
        evicted_name, _ = loaded_chunks.popitem(last=False)
        if IS_TEST_MODE:
            print(f"⚠️ RAM Guard: Evicted {evicted_name} due to high memory usage ({ram_usage_pct:.2f}%)")

# === STEP 4: CropScape Configuration ===
CROPSCAPE_DIR = Path(r"C:\Users\idosc\OneDrive\University\Phd\02_Los_angeles_raw_data\polygonclip_20250428101207_1545744612")  # Path to CropScape data

# === Dynamic Paths (updated via `set_active_paths()`) ===
def set_active_paths():
    global ACTIVE_OUT_DIR, ACTIVE_GRID_DIR
    global GRID_CUSTOM_CHUNKS_DIR, CHUNK_PKL_DIR
    global ENRICHED_CSV, LOG_FILE
    global GRID100_GEOJSON, GRID100_WKTJSON

    # ✅ Always use the full grid and raster data
    ACTIVE_GRID_DIR = OUT_DIR / "grid_data"

    # ✅ Enriched output goes to test or full dir based on mode
    ACTIVE_OUT_DIR = OUT_DIR_TESTS if IS_TEST_MODE else OUT_DIR

    # ✅ Use real grid chunk path (input only)
    GRID_CUSTOM_CHUNKS_DIR = ACTIVE_GRID_DIR / f"{STEP_custom}m_chunks"
    CHUNK_PKL_DIR = GRID_CUSTOM_CHUNKS_DIR

    # Output files
    ENRICHED_CSV = ACTIVE_OUT_DIR / "los_angeles_sensor_locations_2020_2025_post_250m_grid_IDs.csv"
    LOG_FILE     = ACTIVE_OUT_DIR / "process_log.txt"
    GRID100_GEOJSON = ACTIVE_GRID_DIR / f"grid_metadata_{STEP_100}m.geojson"
    GRID100_WKTJSON = ACTIVE_GRID_DIR / f"grid_metadata_{STEP_100}m_wkt.json"

    # Ensure test dir exists (in case of test mode write)
    ACTIVE_OUT_DIR.mkdir(parents=True, exist_ok=True)

    # Ensure all dirs exist
    for p in (ACTIVE_OUT_DIR, ACTIVE_GRID_DIR, GRID_CUSTOM_CHUNKS_DIR):
        p.mkdir(parents=True, exist_ok=True)

# 🛠 Initialize path variables based on default test mode
set_active_paths()

# ─── LOG & TESTING FUNCTIONS ──────────────────────────────────────────────────────

def log_step(step_name, status, details="", start_time=None):
    timestamp = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    duration = ""
    if start_time:
        elapsed = datetime.now() - start_time
        duration = f" (Duration: {elapsed})"
    mem = psutil.virtual_memory()
    cpu = psutil.cpu_percent(interval=None)
    mem_info = f"Memory: {mem.percent:.1f}% used ({mem.used // 1024**2:,} MB)"
    cpu_info = f"CPU: {cpu:.1f}%"
    entry = f"[{timestamp}] {step_name} - {status}{duration}\n{mem_info} | {cpu_info}\n{details}\n\n"
    with open(LOG_FILE, "a", encoding="utf-8") as f:
        f.write(entry)

def test_pipeline_inputs():
    """
    Run a fast preflight test using a dynamically generated sensor inside
    the configured grid area. Ensures both geometry and logic will work.
    """
    print("\n🔎 Running preflight test...")

    # 1. Try generating the first row of custom grid
    try:
        _ = gen_custom_row(0)
        assert len(gen_custom_row.lat_lines) > 1, "lat_lines too short"
        print("✅ custom grid row generation succeeded.")
    except Exception as e:
        print(f"❌ Error during custom grid generation: {e}")
        return False

    # 2. Create a sensor point inside the defined bounding box
    try:
        mock_lat = (NW_LAT + SE_LAT) / 2
        mock_lng = (NW_LNG + SE_LNG) / 2
        mock_wkt = f"POINT({mock_lng:.5f} {mock_lat:.5f})"

        point = wkt_loads(mock_wkt)
        assert isinstance(point, Point), "Generated WKT is not a Point"
        print(f"✅ Mock sensor point generated and parsed: {mock_wkt}")
    except Exception as e:
        print(f"❌ WKT/geometry test failed: {e}")
        return False

    # 3. Optional: validate against grid geometry if grid already exists
    if GRID100_WKTJSON.exists():
        try:
            build_100m_index()
            g100 = match100(mock_lat, mock_lng)
            assert g100 != "NO_MATCH", "Mock point did not match any 100m grid"
            print(f"✅ Mock point matched 100m grid ID: {g100}")
        except Exception as e:
            print(f"❌ Grid matching failed: {e}")
            return False

    print("✅ Preflight test passed.\n")
    return True

def validate_enrichment_output():
    """
    After test-mode enrichment, check if grid IDs were successfully assigned.
    If everything is NO_MATCH, assume something is broken.
    """
    try:
        df = pd.read_csv(ENRICHED_CSV)
        grid_cols = [col for col in df.columns if "gridID" in col]

        if not grid_cols:
            print("❌ No gridID columns found.")
            return False

        # All values are NO_MATCH?
        if df[grid_cols].apply(lambda col: (col == "NO_MATCH").all()).all():
            print("❌ All grid ID columns contain only NO_MATCH.")
            return False

        print("✅ Enrichment test output looks valid.")
        return True

    except Exception as e:
        print(f"❌ Failed to validate enrichment test output: {e}")
        return False

#def test_cropscape_enrichment():
#    print("\n🔎 Running CropScape enrichment test...")

    # Pick a test year based on available CropScape data
#    year = "2021"  # make sure this exists as CDL_2021_clip_*.tif

#    try:
        # Load a known custom  grid geometry (chunk 0000)
#        chunk_file = CHUNK_PKL_DIR / "grid_chunk_0000.parquet"
#        if not chunk_file.exists():
#            print("❌ Test failed: grid_chunk_0000.parquet not found.")
#            return False

#        df_chunk = pd.read_parquet(chunk_file)
#        geom_wkt = df_chunk.iloc[0]["geometry"]  # First custom grid cell

        # Run _worker_crop with test geometry
#        tif_file = next(CROPSCAPE_DIR.glob(f"CDL_{year}_*.tif"), None)
#        if tif_file is None:
#            print(f"❌ Test failed: No .tif file found for year {year}")
#            return False

#        ds = rasterio.open(tif_file)
#        val = _worker_crop(geom_wkt, is_large=False, ds=ds)

#        if val is None:
#            print("⚠️ Test warning: No valid land cover code found — geometry may fall outside raster.")
#            return True  # treat as pass
#        else:
#            print(f"✅ CropScape test returned land cover code: {val}")
#            return True

#    except Exception as e:
#        print(f"❌ CropScape enrichment test failed: {e}")
#        return False
      
# ─── STEP 1: BUILD AND SAVE 100 m GRID ───────────────────────────────────────────
def build_and_save_100m_grid():
    start_time = datetime.now()
    try:
        geod = Geod(ellps="WGS84")

        # compute how many steps along lat and lng
        lat_dist = geod.inv(NW_LNG, SE_LAT, NW_LNG, NW_LAT)[2]
        lng_dist = geod.inv(NW_LNG, NW_LAT, SE_LNG, NW_LAT)[2]
        rows = int(lat_dist // STEP_100)
        cols = int(lng_dist // STEP_100)

        # build cutoff lines
        lat_lines = [SE_LAT]
        for _ in range(rows):
            _, new_lat, _ = geod.fwd(NW_LNG, lat_lines[-1], 0, STEP_100)
            lat_lines.append(new_lat)
        if lat_lines[-1] < NW_LAT: lat_lines.append(NW_LAT)

        lng_lines = [NW_LNG]
        for _ in range(cols):
            new_lng, _, _ = geod.fwd(lng_lines[-1], NW_LAT, 90, STEP_100)
            lng_lines.append(new_lng)
        if lng_lines[-1] > SE_LNG: lng_lines.append(SE_LNG)

        # assemble cells
        records = []
        
        lat_range = range(len(lat_lines)-1)
        if IS_TEST_MODE:
            lat_range = lat_range[:2]  # Only 2 rows in test mode

        for i in tqdm(lat_range, desc="100 m grid rows"):    
            south, north = lat_lines[i], lat_lines[i + 1]
            for j in range(len(lng_lines) - 1):
                west, east = lng_lines[j], lng_lines[j + 1]

                # Build polygon
                polygon = Polygon([
                    (west, south),
                    (east, south),
                    (east, north),
                    (west, north),
                    (west, south),
                ])

                # Accurate geodetic dimensions
                _, _, width_m = geod.inv(west, south, east, south)
                _, _, height_m = geod.inv(west, south, west, north)
                area_m2 = geod.geometry_area_perimeter(polygon)[0]
                size_str = f"{round(width_m)}x{round(height_m)}"

                records.append({
                    "row": i,
                    "col": j,
                    "id": f"{i:03}{j:03}",
                    "bbox_size_m": size_str,
                    "bbox_area_m2": area_m2,
                    "geometry": polygon
                })

        # GeoDataFrame and save GeoJSON
        gdf = gpd.GeoDataFrame(records, geometry="geometry", crs="EPSG:4326")
        print(f"📥 Saving 100 m grid to {GRID100_GEOJSON}")
        gdf.to_file(GRID100_GEOJSON, driver="GeoJSON")

        # convert to WKT and save JSON
        wkt_list = [
            {
                "row":   r["row"],
                "col":   r["col"],
                "id":    r["id"],
                "bbox_size_m": r["bbox_size_m"],
                "bbox_area_m2": r["bbox_area_m2"],
                "geometry": r["geometry"].wkt
            }
            for _, r in gdf.iterrows()
        ]
        print(f"📥 Saving 100 m grid (WKT) to {GRID100_WKTJSON}")
        with open(GRID100_WKTJSON, "w") as f:
            json.dump(wkt_list, f, indent=2)
        log_step(
            "STEP 1: Build and Save 100m Grid",
            "✅ Completed",
            details=f"{len(gdf):,} cells saved to GeoJSON and WKT",
            start_time=start_time
        )
    except Exception:
        tb = traceback.format_exc()
        log_step("STEP 1: Build and Save 100m Grid", "❌ Failed", details=tb, start_time=start_time)
        raise

# ─── STEP 2: BUILD & CHUNK CUSTOM GRID (STREAMING) ─────────────────────────────────
# f"{CUSTOM_STEP_SIZE}m_gridID_location_{q}
def gen_custom_row(i):
    """
    Build all cells for the i-th latitude strip.
    Caches lat_lines & lng_lines on first call.
    Returns a list of dictionary records (one per grid cell).
    """
    geod = Geod(ellps="WGS84")
    if not hasattr(gen_custom_row, "lat_lines"):
        # Calculate latitude cutoffs
        lat_dist = geod.inv(NW_LNG, SE_LAT, NW_LNG, NW_LAT)[2]
        rows = int(lat_dist // STEP_custom)
        ll = [SE_LAT]
        for _ in range(rows):
            _, new_lat, _ = geod.fwd(NW_LNG, ll[-1], 0, STEP_custom)
            ll.append(new_lat)
        if ll[-1] < NW_LAT:
            ll.append(NW_LAT)
        gen_custom_row.lat_lines = ll

        # Calculate longitude cutoffs
        lng_dist = geod.inv(NW_LNG, NW_LAT, SE_LNG, NW_LAT)[2]
        cols = int(lng_dist // STEP_custom)
        ml = [NW_LNG]
        for _ in range(cols):
            new_lng, _, _ = geod.fwd(ml[-1], NW_LAT, 90, STEP_custom)
            ml.append(new_lng)
        if ml[-1] > SE_LNG:
            ml.append(SE_LNG)
        gen_custom_row.lng_lines = ml

    south = gen_custom_row.lat_lines[i]
    north = gen_custom_row.lat_lines[i + 1]
    row_cells = []

    for j, (west, east) in enumerate(zip(gen_custom_row.lng_lines, gen_custom_row.lng_lines[1:])):
        polygon = Polygon([
            (west, south),
            (east, south),
            (east, north),
            (west, north),
            (west, south),
        ])

        # Measure in meters
        _, _, width_m = geod.inv(west, south, east, south)
        _, _, height_m = geod.inv(west, south, west, north)
        area_m2 = geod.geometry_area_perimeter(polygon)[0]
        size_str = f"{round(width_m)}x{round(height_m)}"

        row_cells.append({
            "row": i,
            "col": j,
            "id": f"{i:03}{j:03}",
            "bbox_size_m": size_str,
            "bbox_area_m2": area_m2,
            "geometry": polygon.wkt
        })

    return row_cells

def gen_custom_row_block(i_start, i_end):
    """Generate a block of rows in the range [i_start, i_end)."""
    block = []
    for i in range(i_start, i_end):
        block.extend(gen_custom_row(i))
    return block

def run_row_block(args):
    """Wrapper for pool.imap to handle row block arguments."""
    return gen_custom_row_block(*args)

def build_and_chunk_custom_grid():
    """
    Build the full 3 m grid in chunks and save to disk using Parquet format.
    Automatically flushes to disk early if memory usage gets too high.
    """
    start_time = datetime.now()
    total_written = 0
    try:
        _ = gen_custom_row(0)
        total_rows = len(gen_custom_row.lat_lines) - 1

        chunk_size = 1_000_000
        MAX_RAM_PCT = 85
        batch = []
        chunk_idx = 0

        block_size = 2 if IS_TEST_MODE else 10
        row_blocks = [(i, min(i + block_size, total_rows)) for i in range(0, total_rows, block_size)]

        if IS_TEST_MODE:
            row_blocks = row_blocks[:1]  # now it's defined and safe to slice

        print(f"🔨 Generating {STEP_custom}m grid rows in parallel (block mode)…")
        with Pool(NUM_CORES) as pool:
            for row_cells in tqdm(
                pool.imap_unordered(run_row_block, row_blocks, chunksize=2),
                total=len(row_blocks),
          
                desc="custom row blocks"
        ):
                batch.extend(row_cells)

                # Flush to disk if memory usage is too high or batch too large
                mem_pct = psutil.virtual_memory().percent
                if mem_pct > MAX_RAM_PCT or len(batch) >= chunk_size:
                    df_chunk = pd.DataFrame(batch)
                    out = CHUNK_PKL_DIR / f"grid_chunk_{chunk_idx:04}.parquet"
                    df_chunk.to_parquet(out, index=False)
                    print(f"  ✅ Wrote chunk {chunk_idx:04} ({len(batch)} cells)")
                    total_written += len(batch)
                    chunk_idx += 1
                    # 🔒 Hard limit on number of chunks in test mode
                    if IS_TEST_MODE and chunk_idx >= 10:
                        print("🧪 Reached max chunk limit in test mode (10 chunks).")
                        break
                    batch.clear()

        # Write final chunk if any remaining cells
        if batch:
            df_chunk = pd.DataFrame(batch)
            out = CHUNK_PKL_DIR / f"grid_chunk_{chunk_idx:04}.parquet"
            df_chunk.to_parquet(out, index=False)
            print(f"  ✅ Wrote final chunk {chunk_idx:04} ({len(batch)} cells)")
            total_written += len(batch)

        print(f"✅ STEP 2 complete: {chunk_idx+1} chunks in {CHUNK_PKL_DIR}")

        log_step(
            "STEP 2: Build and Chunk custom 3m Grid",
            "✅ Completed",
            details=f"{chunk_idx+1} chunks written, {total_written:,} total cells",
            start_time=start_time
        )
    except Exception:
        tb = traceback.format_exc()
        log_step("STEP 2: Build and Chunk custom m Grid", "❌ Failed", details=tb, start_time=start_time)
        raise

# ─── STEP 3: ENRICH SENSORS WITH 100 m AND custom GRID IDS ─────────────────────────────────

# ─── GLOBAL INDEXES & CACHE ────────────────────────────────────────────────────
tree100       = None     # STRtree for 100 m grid
id100map      = None     # mapping from 100 m geometries → id strings
chunk_index   = []       # list of {"name":..., "bbox":(...)}, one per custom chunk
loaded_chunk  = {        # cache for the last‐used custom chunk
    "name": None,
    "geoms": None,
    "ids":   None,
    "tree":  None
}
geoms100 = []    # list of shapely geometries for the 100 m grid

def safe_parse_coords(s):
    """Parse a string like '(47.78, -122.27)' into a (lat, lon) tuple."""
    try:
        if isinstance(s, str):
            s = s.strip().replace("[", "(").replace("]", ")")
        val = ast.literal_eval(s)
        if isinstance(val, (list, tuple)) and len(val) == 2:
            return float(val[0]), float(val[1])
    except:
        return None

def build_100m_index():
    global tree100, id100map, geoms100
    data = json.load(open(GRID100_WKTJSON, "r"))
    geoms = [wkt_loads(rec["geometry"]) for rec in data]
    ids = [rec["id"] for rec in data]
    geoms100 = geoms
    tree100 = STRtree(geoms100)
    id100map = {i: ids[i] for i in range(len(ids))}

def _index_chunk(chunk_file):
    """Helper for parallel index building. Returns bounding box metadata."""
    name = chunk_file.stem
    df = pd.read_parquet(chunk_file)
    geoms = [wkt_loads(wkt) for wkt in df["geometry"]]
    bnds = [g.bounds for g in geoms if hasattr(g, "bounds")]
    minx = min(b[0] for b in bnds)
    miny = min(b[1] for b in bnds)
    maxx = max(b[2] for b in bnds)
    maxy = max(b[3] for b in bnds)
    return {"name": name, "bbox": (minx, miny, maxx, maxy)}

def build_custom_chunk_index():
    """Scan all .parquet chunk files and build bounding box index in parallel for the custom grid."""
    global chunk_index
    chunk_files = sorted(CHUNK_PKL_DIR.glob("grid_chunk_*.parquet"), key=lambda p: 0 if "0000" in p.name else 1)

    with Pool(NUM_CORES) as pool:
        chunk_index = list(tqdm(
            pool.imap_unordered(_index_chunk, chunk_files, chunksize=2),
            total=len(chunk_files),
            desc="Indexing custom chunks"
        ))

def match100(lat, lon):
    """
    Return the 100 m grid ID containing (lat,lon), or 'NO_MATCH'.
    Handles boundary cases by using .covers() and picks the lowest zero padded ID.
    """
    pt = Point(lon, lat)

    candidates = []
    # tree100.query(pt) may return either Geometry objects or integer indices into geoms100
    for candidate in tree100.query(pt):
    # candidate is always an index
        geom = geoms100[candidate]

        if geom.covers(pt):
            candidates.append(id100map[candidate])  # direct indexing, avoid geometry key
        # if the point is on a boundary, we need to check all candidates

    # if we found one or more, pick the lexicographically smallest (zero‑padded) ID
    if candidates:
        return min(candidates)
    return "NO_MATCH"

def match_custom(lat, lon):
    """
    Return the custom grid ID containing (lat,lon), or 'NO_MATCH'.
    Caches the last used chunk's geoms/ids/tree for speed.
    """
    pt = Point(lon, lat)

    for entry in chunk_index:
        minx, miny, maxx, maxy = entry["bbox"]
        if not (minx <= lon <= maxx and miny <= lat <= maxy):
            continue

        name = entry["name"]
        # load & cache this chunk if not already
        if loaded_chunk["name"] != name:
            df = pd.read_parquet(CHUNK_PKL_DIR / f"{name}.parquet")
            geoms = [wkt_loads(wkt) for wkt in df["geometry"]]
            ids   = df["id"].tolist()
            tree  = STRtree(geoms)
            loaded_chunk.update({
                "name": name,
                "geoms": geoms,
                "ids":   ids,
                "tree":  tree
            })

        tree  = loaded_chunk["tree"]
        geoms = loaded_chunk["geoms"]
        ids   = loaded_chunk["ids"]

        # collect all chunk IDs whose geometry covers this point (includes boundaries)
        candidates = []
        for candidate in tree.query(pt):
            geom = geoms[candidate]  # always use index directly
            if geom.covers(pt):
                candidates.append(ids[candidate])  # direct indexing, avoid geometry key
        if candidates:
            # pick the lowest zero‑padded ID when on a boundary shared by multiple cells
            return min(candidates)

    return "NO_MATCH"

def _worker_row(data):
    """
    Process a full row of location_* columns.
    Returns a dict of all new grid IDs.
    """
    idx, row = data
    
    # 📋 TEST-MODE SMOKE TEST: show the first row’s location_* values
    if IS_TEST_MODE and idx == 0:
        print("🔍 entering _worker_row idx=0; locs:",
              {c: row[c] for c in row.index if c.startswith("location_")})

    result = {"idx": idx}
    for col in row.index:
        if col.startswith("location_"):
            coords = safe_parse_coords(row[col])
            if coords and isinstance(coords, (list, tuple)) and len(coords) == 2:
                lat, lon = coords
                g100 = match100(lat, lon)
                g_custom = match_custom(lat, lon)

                # 👇🏽 BONUS DEBUG: if it's the dummy row, print diagnostics
                if IS_TEST_MODE and "dummy" in str(row.get(f"type_{col.replace('location_', '')}", "")):
                    print("🔬 DEBUG: Processing dummy row")
                    print(f"     Column: {col}")
                    print(f"     Coords: ({lat}, {lon})")
                    print(f"     match_custom: {g_custom}")
            else:
                g100 = g_custom = "NO_MATCH"

            result[f"100m_gridID_{col}"] = g100
            result[f"{STEP_custom}m_gridID_{col}"] = g_custom
    return result

def init_worker():
    """
    Pool initializer for Step 3:
      1) build the 100 m index,
      2) load the prebuilt custom chunk_index from disk (no Pool here),
      3) reset the per-worker cache.
    """
    global tree100, id100map, chunk_index, loaded_chunk

    # 1) 100 m index
    try:
        build_100m_index()
    except Exception as e:
        print(f"[init_worker] build_100m_index error: {e}")

    # 2) load the custom m chunk_index JSON
    CHUNK_INDEX_FILE = ACTIVE_GRID_DIR / f"{STEP_custom}m_chunk_index.json"
    try:
        with open(CHUNK_INDEX_FILE, "r") as f:
            chunk_index = json.load(f)
    except Exception as e:
        print(f"[init_worker] failed to load {STEP_custom}m chunk_index: {e}")
        chunk_index = []

    # 3) reset the chunk cache
    loaded_chunk = {
        "name":  None,
        "geoms": None,
        "ids":   None,
        "tree":  None
    }

def enrich_sensors():
    """STEP 3: Enrich all location_* columns with 100 m and custom grid IDs."""
    start_time = datetime.now()
    row_count = 0
    try:
        build_100m_index()
        build_custom_chunk_index()

        # Persist the chunk_index for the workers
        CHUNK_INDEX_FILE = ACTIVE_GRID_DIR / f"{STEP_custom}m_chunk_index.json"
        with open(CHUNK_INDEX_FILE, "w") as f:
            # chunk_index is a list of {"name":..., "bbox":(...)}
            json.dump(chunk_index, f)

        # Force-load chunk_0000 to make sure it's cached before injecting dummy
        chunk_path = CHUNK_PKL_DIR / "grid_chunk_0000.parquet"
        df_chunk = pd.read_parquet(chunk_path)
        geoms = [wkt_loads(wkt) for wkt in df_chunk["geometry"]]
        ids = df_chunk["id"].tolist()
        tree = STRtree(geoms)
        loaded_chunk.update({
            "name": "grid_chunk_0000",
            "geoms": geoms,
            "ids": ids,
            "tree": tree
        })

        # 2) load sensor table
        if ENRICHED_CSV.exists():
            df = pd.read_csv(ENRICHED_CSV)
        else:
            df = pd.read_csv(SENSOR_FILE)

        # Inject a dummy sensor in the middle of the bounding box during test mode (custom grid)
        if IS_TEST_MODE:
            dummy_rows = []

            # Dummy from custom grid using actual bbo
            chunk_file = CHUNK_PKL_DIR / "grid_chunk_0000.parquet"
            grid_custom_df   = pd.read_parquet(chunk_file)
            geom_custom      = wkt_loads(grid_custom_df.iloc[0]["geometry"])
            lat_custom, lon_custom = geom_custom.centroid.y, geom_custom.centroid.x
            dummy_custom = {
                **{col: "" for col in df.columns},
                "location_2021_Q1": f"({lat_custom:.6f}, {lon_custom:.6f})",
                "type_2021_Q1":      "dummy_custom"
            }
            dummy_rows.append(dummy_custom)

            # Dummy from 100m grid
            data_100m = json.load(open(GRID100_WKTJSON, "r"))
            geom_100m = wkt_loads(data_100m[0]["geometry"])
            lat_100m, lng_100m = geom_100m.centroid.y, geom_100m.centroid.x
            dummy_100m = {
                **{col: "" for col in df.columns},
                "location_2021_Q2": f"({lat_100m:.6f}, {lng_100m:.6f})",
                "type_2021_Q2": "dummy_100m"
            }
            dummy_rows.append(dummy_100m)
        
            df = pd.concat([pd.DataFrame(dummy_rows), df.head(3)], ignore_index=True)

        loc_cols = [c for c in df.columns if c.startswith("location_")]

        # 3) process all rows in parallel (only one pool needed)
        print(f"\n🔄 Enriching all rows …")
        results = []
        temp_files = []
        max_mem_pct = 80  # Don't exceed 80% memory

        with Pool(NUM_CORES, initializer=init_worker) as pool:
            it = pool.imap_unordered(_worker_row, df.iterrows())
            for res in tqdm(it, total=len(df), desc="Enriching"):
                results.append(res)
                row_count += 1

                # 🔍 Check memory usage
                mem_pct = psutil.virtual_memory().percent
                if mem_pct > max_mem_pct:
                    tf = tempfile.NamedTemporaryFile(delete=False, suffix=".pkl")
                    pickle.dump(results, tf)
                    temp_files.append(tf.name)
                    tf.close()
                    results.clear()
                    print(f"💾 Memory {mem_pct:.1f}% — offloaded batch to disk: {tf.name}")

        # 🔁 Load disk-stored batches
        for path in temp_files:
            with open(path, "rb") as f:
                results.extend(pickle.load(f))
            os.remove(path)

        # 🔁 Merge back
        for r in results:
            idx = r.pop("idx")
            for col, val in r.items():
                df.at[idx, col] = val

        # 4) save enriched table
        df = df.drop(columns=["timestamp_dt"], errors="ignore")
        df.to_csv(ENRICHED_CSV, index=False)
        print(f"\n✅ Enriched sensors saved to {ENRICHED_CSV!r}")

        log_step(
            "STEP 3: Enrich Sensors",
            "✅ Completed",
            details=f"{row_count:,} rows processed and saved to {ENRICHED_CSV}",
            start_time=start_time
        )
    except Exception:
        tb = traceback.format_exc()
        log_step("STEP 3: Enrich Sensors", "❌ Failed", details=tb, start_time=start_time)
        raise

# ─── STEP 4: ENRICH SENSORS WITH CROPSCAPE DATA ────────────────────────────────

# ─── GLOBAL INDEXES & CACHE ──────────────────────────────────────────

_tif_cache = {"year": None, "dataset": None}
_100m_cache = {}  # cache for the 100m grid
loaded_chunks = OrderedDict()  # LRU cache for chunk data

# ─── FUNCTIONS & RUNNING CODE ────────────────────────────────────────
def sort_by_id(rec):
    return rec["id"]

def _get_100m_data():
    global _100m_cache
    if not _100m_cache:
        # first time only: load & parse the JSON
        with open(GRID100_WKTJSON, "r") as f:
            recs = json.load(f)
        recs.sort(key=sort_by_id)
        geoms = [wkt_loads(rec["geometry"]) for rec in recs]

        _100m_cache["records"] = recs
        _100m_cache["geoms100"]  = geoms
    return _100m_cache["records"], _100m_cache["geoms100"]

def load_sensor_data():
    """
    Load the base enriched CSV and return a safe working copy.
    """
    if not ENRICHED_CSV.exists():
        raise FileNotFoundError(f"❌ SENSOR_FILE not found: {ENRICHED_CSV}")
    
    df = pd.read_csv(ENRICHED_CSV)
    print(f"📥 Loaded {len(df)} sensor rows from {ENRICHED_CSV.name}")

    #if IS_TEST_MODE:
    #    df = df.copy().head(5)  # Use only 5 rows in test mode
    #    print("🔬 TEST MODE: Using first 5 rows only")

    return df.copy()

def create_cropscape_lookup():
    """
    Scan the CROPSCAPE_DIR for valid .tif files and build a {year: Path} lookup.
    Only years in `year_range` are included.
    Warns about missing years but does not raise errors.
    """
    lookup = {}
    missing_years = []
    bad_files = []

    tif_files = list(CROPSCAPE_DIR.glob("CDL_*.tif"))
    print(f"🔍 Found {len(tif_files)} TIFF files in {CROPSCAPE_DIR}")

    for file in tif_files:
        try:
            # Expected format: CDL_<year>_clip_<...>.tif
            year = int(file.name.split("_")[1])
            if year in year_range:
                lookup[year] = file
        except Exception:
            bad_files.append(file.name)

    # Report issues
    for y in year_range:
        if y not in lookup:
            print(f"⚠️  Missing CropScape file for year {y} (will be skipped)")
    if bad_files:
        print(f"⚠️  Skipped {len(bad_files)} malformed TIFF filenames:", bad_files)

    print(f"✅ CropScape lookup ready with {len(lookup)} years.")
    return lookup

def get_tif_for_year(year, lookup):
    """
    Return an open rasterio dataset for the requested year.
    Ensures only one file is open at a time.
    """
    if _tif_cache["year"] == year:
        return _tif_cache["dataset"]

    # Close the previous dataset
    if _tif_cache["dataset"] is not None:
        try:
            _tif_cache["dataset"].close()
        except Exception:
            pass

    tif_path = lookup.get(year)
    if not tif_path or not tif_path.exists():
        raise FileNotFoundError(f"❌ No TIFF file found for year {year}")

    ds = rasterio.open(tif_path)
    _tif_cache["year"] = year
    _tif_cache["dataset"] = ds

    print(f"🗂️  Loaded TIFF for year {year}")
    return ds

def grid_id_worker(row):
    """
    Match one sensor row against the 100m and custom grids for each timepoint.
    Returns a dictionary of new columns to add. In test mode, includes diagnostic fields.
    """
    global tree100, geoms100, id100map, chunk_index, loaded_chunks

    # Ensure 100m index exists in the worker
    if DO_100M_CROPSCAPE and tree100 is None:
        build_100m_index()

    # Ensure 3m chunk index is loaded
    if not chunk_index:
        with open(ACTIVE_GRID_DIR / f"{STEP_custom}m_chunk_index.json", "r") as f:
            chunk_index = json.load(f)

    # Initialize chunk cache
    MAX_CHUNKS_IN_MEMORY = 5  # limit per worker

    if loaded_chunks is None:
        loaded_chunks = OrderedDict()

    result = {}

    if IS_TEST_MODE:
        result["sensor_index"] = row["sensor_index"]

    for col in row.index:
        if col.startswith("location_"):
            coords = safe_parse_coords(row[col])
            if not coords or len(coords) != 2:
                continue

            lat, lon = coords[0], coords[1]
            quarter = col.replace("location_", "")
            year = int(quarter.split("_")[0])

            # === Match 100m Grid ===
            if DO_100M_CROPSCAPE:
                gid100 = match100(lat, lon)
                result[f"100m_gridID_{col}"] = gid100

            # === Match Custom Grid ===
            gid_custom = match_custom(lat, lon)
            result[f"{STEP_custom}m_gridID_{col}"] = gid_custom

            # === Determine the chunk name for the custom grid ID ===
            chunk_name = next(
                (item["name"] for item in chunk_index
                if item["bbox"][0] <= lon <= item["bbox"][2] and item["bbox"][1] <= lat <= item["bbox"][3]),
                None
            )

            # If already cached, mark as recently used
            if chunk_name in loaded_chunks:
                loaded_chunks.move_to_end(chunk_name)

            result[f"{STEP_custom}m_chunk_{col}"] = chunk_name

            # === Load chunk into memory if not already present ===
            if chunk_name and chunk_name not in loaded_chunks:
                # RAM guard: evict oldest chunk if memory too full
                if psutil.virtual_memory().percent >= MEMORY_LIMIT_PCT and loaded_chunks:
                    evicted_name, _ = loaded_chunks.popitem(last=False)
                    if IS_TEST_MODE:
                        print(f"⚠️ RAM Guard: Evicted {evicted_name} due to high memory usage")
                chunk_path = CHUNK_PKL_DIR / f"{chunk_name}.parquet"
                try:
                    df_chunk = pd.read_parquet(chunk_path, columns=["id", "geometry"])

                    # === LRU Eviction if over limit ===
                    if len(loaded_chunks) >= MAX_CHUNKS_IN_MEMORY:
                        evicted_name, _ = loaded_chunks.popitem(last=False)
                        if IS_TEST_MODE:
                            print(f"🧹 Evicted chunk from memory: {evicted_name}")

                    # === Add to cache and mark as most recently used ===
                    loaded_chunks[chunk_name] = df_chunk
                    if IS_TEST_MODE:
                        print(f"📦 Loaded chunk: {chunk_name}")

                except Exception as e:
                    print(f"❌ Failed to load chunk {chunk_name}: {e}")
                    loaded_chunks[chunk_name] = None

            # === TEST MODE DIAGNOSTICS ===
            if IS_TEST_MODE:
                result[f"found_{STEP_custom}m_gridID_{col}"] = gid_custom
                result[f"{STEP_custom}m_chunk_loaded_{col}"] = chunk_name in loaded_chunks
                if DO_100M_CROPSCAPE:
                    result[f"found_100m_gridID_{col}"] = gid100

    return result

def land_cover_worker_custom(row, year, lookup):
    """
    Enrich one sensor row for Q1–Q4 with land cover data using both custom and 100m grids.
    Calls grid_id_worker internally to retrieve all necessary grid and chunk info.
    Uses rasterio.mask() with fallback to center sampling if needed.
    """

    global tree100, geoms100, id100map, chunk_index, loaded_chunks, _tif_cache

    # === Call grid_id_worker internally ===
    grid_info = grid_id_worker(row)

    result = {}
    mode_val = None
    mode_val_custom = None  # Ensure it's always defined
    chunk_cache = OrderedDict()
    MAX_CHUNKS_IN_MEMORY = 5

    # A – Load and cache the .tif file for the given year
    if _tif_cache["year"] != year:
        _tif_cache["dataset"] = get_tif_for_year(year, lookup)
        _tif_cache["year"] = year

    tif = _tif_cache["dataset"]

    # === Custom_step Enrichment ===
    # Get the chunk name for the custom grid ID
    chunk_col_q1 = f"{STEP_custom}m_chunk_location_{year}_Q1"
    chunk_name = grid_info.get(chunk_col_q1)

    # If already cached, mark as recently used
    if chunk_name in loaded_chunks:
        loaded_chunks.move_to_end(chunk_name)

    # === Load chunk into memory if not already present ===
    if chunk_name and chunk_name not in loaded_chunks:
        # RAM guard: evict oldest chunk if memory too full
        enforce_ram_limit()  # Ensure memory stays within safe limits before loading new data

        chunk_path = CHUNK_PKL_DIR / f"{chunk_name}.parquet"
        try:
            df_chunk = pd.read_parquet(chunk_path, columns=["id", "geometry"])

            # === LRU Eviction if over limit ===
            if len(loaded_chunks) >= MAX_CHUNKS_IN_MEMORY:
                evicted_name, _ = loaded_chunks.popitem(last=False)
                if IS_TEST_MODE:
                    print(f"🧹 Evicted chunk from memory: {evicted_name}")

            # === Add to cache and mark as most recently used ===
            loaded_chunks[chunk_name] = df_chunk
            if IS_TEST_MODE:
                print(f"📦 Loaded chunk: {chunk_name}")

        except Exception as e:
            print(f"❌ Failed to load chunk {chunk_name}: {e}")
            loaded_chunks[chunk_name] = None

    grid_id_q1 = grid_info.get(f"{STEP_custom}m_gridID_location_{year}_Q1")
    df_chunk = loaded_chunks.get(chunk_name)

    if df_chunk is not None:
        if IS_TEST_MODE:
            print(f"loading chunk {chunk_name} for {year} Q1")
        
        geom_row = df_chunk[df_chunk["id"] == grid_id_q1]
        if IS_TEST_MODE:
            print(f"  Found {len(geom_row)} rows for GID {grid_id_q1}")

        if not geom_row.empty:
            if IS_TEST_MODE:
                print("✅ Entered geom_row block")  # DEBUG: Confirm entry
            try:
                geom_raw = geom_row.iloc[0]["geometry"]
                if isinstance(geom_raw, str):
                    geom_custom = wkt_loads(geom_raw)
                else:
                    geom_custom = geom_raw

                if IS_TEST_MODE:
                    print(f"📏 Geometry type: {type(geom_raw)}")
                    print(f"📐 Geometry: {str(geom_raw)[:100]}...")

                # === Reproject to raster CRS ===
                project = Transformer.from_crs("EPSG:4326", tif.crs, always_xy=True).transform
                if IS_TEST_MODE:
                    print("🧭 Reprojecting geometry...")
                geom_proj = transform(project, geom_custom)
                if IS_TEST_MODE:
                    print(f"🗺️ Reprojected geometry bounds: {geom_proj.bounds}")

                mode_val_custom = None

                # === Determine raster resolution ===
                res_x, res_y = tif.res
                raster_cell_area = abs(res_x * res_y)
                grid_area = geom_proj.area

                if IS_TEST_MODE:
                    print(f"📐 Raster res: {res_x:.2f} x {res_y:.2f}, cell area: {raster_cell_area:.2f}")
                    print(f"📦 Grid area: {grid_area:.2f}")

                if grid_area < raster_cell_area:
                    # Small grid — find overlap with raster cells
                    window = rasterio.features.geometry_window(tif, [geom_proj], pad_x=1, pad_y=1)
                    data = tif.read(1, window=window)
                    window_transform = tif.window_transform(window)

                    # explicitly mask out nodata and zero values
                    nodata = tif.nodata
                    if nodata is not None:
                        invalid = (data == nodata) | (data == 0)
                    else:
                        invalid = (data == 0)

                    # only iterate over valid pixels
                    rows, cols = np.where(~invalid)
                    unique_vals = {}
                    for r, c in zip(rows, cols):
                        val = int(data[r, c])
                        # build the pixel’s bounds and intersect
                        px_geom = box(
                            *rasterio.transform.xy(window_transform, r, c, offset='ul'),
                            *rasterio.transform.xy(window_transform, r, c, offset='lr')
                        )
                        overlap_area = px_geom.intersection(geom_proj).area
                        if overlap_area > 0:
                            unique_vals[val] = unique_vals.get(val, 0) + overlap_area

                    if unique_vals:
                        mode_val_custom = max(unique_vals.items(), key=lambda x: x[1])[0]
                        if IS_TEST_MODE:
                            print(f"📊 Overlap areas by value: {unique_vals}")
                            print(f"🌾 Selected by overlap: {mode_val_custom}")
                else:
                    # Large grid — fall back to mask + mode
                    try:
                        out_image, _ = mask(tif, [geom_proj], crop=True)
                        values = np.array(out_image).flatten()
                        if IS_TEST_MODE:
                            print(f"🖼️ Mask returned {len(values)} raw pixels")
                        if tif.nodata is not None:
                            values = values[values != tif.nodata]
                        values = values[values != 0]
                        if IS_TEST_MODE:
                            print(f"✅ {len(values)} pixels remain after filtering")
                        if len(values):
                            mode_val_custom = np.bincount(values).argmax()
                            if IS_TEST_MODE:
                                print(f"🌾 Masked land cover for custom GID {grid_id_q1}: {mode_val_custom}")
                    except Exception as e:
                        if IS_TEST_MODE:
                            print(f"❌ Custom grid masking failed for GID {grid_id_q1}: {e}")

                if mode_val_custom is not None:
                    result[f"CropScape_{STEP_custom}m_{year}_Q1"] = int(mode_val_custom)

            except Exception as e:
                print(f"❌ Exception during geom_row processing: {e}")

        else:
            if IS_TEST_MODE:
                print(f"⚠️ Custom grid ID {grid_id_q1} not found in chunk {chunk_name}; leaving as null")
    else:
        if IS_TEST_MODE:
            print(f"❌ Chunk {chunk_name} was not loaded correctly (df_chunk is None); skipping custom enrichment")
    
    # Reuse for Q2–Q4
    Q_range = ['Q2', 'Q3', 'Q4']
    for Q in Q_range:
        gid_q_col = f"{STEP_custom}m_gridID_location_{year}_{Q}"
        chunk_col_q = f"{STEP_custom}m_chunk_location_{year}_{Q}"
        gid_q = grid_info.get(gid_q_col)
        chunk_name_q = grid_info.get(chunk_col_q)

        # Case 1: same GID as Q1 — reuse
        if gid_q == grid_id_q1 and mode_val_custom is not None:
            if IS_TEST_MODE:
                print(f"🔁 {gid_q_col} same as Q1 — reusing land cover {mode_val_custom}")
            result[f"CropScape_{STEP_custom}m_{year}_{Q}"] = int(mode_val_custom)
            continue

        # Case 2: different GID — rerun the same logic
        df_chunk_q = loaded_chunks.get(chunk_name_q)
        if df_chunk_q is None and chunk_name_q:
            try:
                df_chunk_q = pd.read_parquet(CHUNK_PKL_DIR / f"{chunk_name_q}.parquet", columns=["id", "geometry"])
                 # ——— RAM guard (just like Q1) ———
                enforce_ram_limit() # Ensure memory stays within safe limits before loading new data

                # ——— LRU eviction if too many chunks ———
                if len(loaded_chunks) >= MAX_CHUNKS_IN_MEMORY:
                    evicted_name, _ = loaded_chunks.popitem(last=False)
                    if IS_TEST_MODE:
                        print(f"🧹 Evicted chunk from memory: {evicted_name}")

                loaded_chunks[chunk_name_q] = df_chunk_q
                if IS_TEST_MODE:
                    print(f"📦 Loaded chunk: {chunk_name_q}")
            except Exception as e:
                if IS_TEST_MODE:
                    print(f"❌ Failed to load chunk {chunk_name_q}: {e}")
                loaded_chunks[chunk_name_q] = None
                continue  # skip this Q

        if df_chunk_q is not None:
            geom_row_q = df_chunk_q[df_chunk_q["id"] == gid_q]
            if not geom_row_q.empty:
                try:
                    geom_raw_q = geom_row_q.iloc[0]["geometry"]
                    geom_custom_q = wkt_loads(geom_raw_q) if isinstance(geom_raw_q, str) else geom_raw_q

                    # === Reproject to raster CRS (copied from Q1) ===
                    project = Transformer.from_crs("EPSG:4326", tif.crs, always_xy=True).transform
                    if IS_TEST_MODE:
                        print(f"🧭 Reprojecting geometry for {year} {Q}…")
                    geom_proj_q = transform(project, geom_custom_q)
                    if IS_TEST_MODE:
                        print(f"🗺️ Reprojected bounds for {year} {Q}: {geom_proj_q.bounds}")

                    res_x, res_y = tif.res
                    raster_cell_area = abs(res_x * res_y)
                    grid_area_q = geom_proj_q.area
                    mode_val_q = None
                        
                    if grid_area_q < raster_cell_area:
                        # Small grid — find overlap with raster cells
                        window = rasterio.features.geometry_window(tif, [geom_proj_q], pad_x=1, pad_y=1)
                        data = tif.read(1, window=window)
                        window_transform = tif.window_transform(window)

                        # explicitly mask out nodata and zero values
                        nodata = tif.nodata
                        if nodata is not None:
                            invalid = (data == nodata) | (data == 0)
                        else:
                            invalid = (data == 0)

                        # only iterate over valid pixels
                        rows, cols = np.where(~invalid)
                        unique_vals = {}
                        for r, c in zip(rows, cols):
                            val = int(data[r, c])
                            # build the pixel’s bounds and intersect
                            px_geom = box(
                                *rasterio.transform.xy(window_transform, r, c, offset='ul'),
                                *rasterio.transform.xy(window_transform, r, c, offset='lr')
                            )
                            overlap_area = px_geom.intersection(geom_proj_q).area
                            if overlap_area > 0:
                                unique_vals[val] = unique_vals.get(val, 0) + overlap_area

                        if unique_vals:
                            mode_val_q = max(unique_vals.items(), key=lambda x: x[1])[0]
                            if IS_TEST_MODE:
                                print(f"📊 Overlap areas by value: {unique_vals}")
                                print(f"🌾 Selected by overlap: {mode_val_q}")

                    else:
                        # Large grid — fall back to mask + mode
                        try:
                            out_image, _ = mask(tif, [geom_proj_q], crop=True)
                            values = np.array(out_image).flatten()
                            if IS_TEST_MODE:
                                print(f"🖼️ Mask returned {len(values)} raw pixels")
                            if tif.nodata is not None:
                                values = values[values != tif.nodata]
                            values = values[values != 0]
                            if IS_TEST_MODE:
                                print(f"✅ {len(values)} pixels remain after filtering")
                            if len(values):
                                mode_val_q = np.bincount(values).argmax()
                                if IS_TEST_MODE:
                                    print(f"🌾 Masked land cover for custom GID {gid_q}: {mode_val_q}")
                        except Exception as e:
                            if IS_TEST_MODE:
                                print(f"❌ Custom grid masking failed for GID {gid_q}: {e}")

                    # back to the same try-level
                    if mode_val_q is not None:
                        result[f"CropScape_{STEP_custom}m_{year}_{Q}"] = int(mode_val_q)

                except Exception as e:
                    print(f"❌ Exception during geom_row processing: {e}")

            else:
                if IS_TEST_MODE:
                    print(f"⚠️ Custom grid ID {gid_q} not found in chunk {chunk_name_q}; leaving as null")
        else:
            if IS_TEST_MODE:
                print(f"❌ Chunk {chunk_name_q} was not loaded correctly (df_chunk is None); skipping custom enrichment")

    # === Assemble and return ===
    row_result = {"sensor_index": row["sensor_index"], **result}
    if IS_TEST_MODE:
        print(f"🔬 TEST MODE: row_result for {row['sensor_index']}: {row_result}")
    return row_result

def load_100m_grid_data():
    """Load GRID100_WKTJSON into memory (per worker)."""
    global geoms100, id100map

    with open(GRID100_WKTJSON, "r") as f:
        records = json.load(f)

    # Convert to lookup structures
    geoms100 = [wkt_loads(rec["geometry"]) for rec in records]
    id100map = {rec["id"]: idx for idx, rec in enumerate(records)}

    if IS_TEST_MODE:
        print(f"✅ Loaded {len(geoms100)} 100m grid cells into memory")

def land_cover_worker_100m(row, year, lookup):
    """
    Enrich one sensor row for Q1–Q4 with land cover data using the 100m grid.
    """

    global geoms100, id100map, _tif_cache

    # 1) Retrieve grid ID info
    grid_info = grid_id_worker(row)

    result = {}
    mode_val = None  # Track final value

    # 2) Load & cache the right TIFF for this year
    if _tif_cache["year"] != year:
        _tif_cache["dataset"] = get_tif_for_year(year, lookup)
        _tif_cache["year"]    = year
    tif = _tif_cache["dataset"]

    # 3) Retrieve 100m Grid ID
    gid100_col = f"100m_gridID_location_{year}_Q1"
    gid100 = str(grid_info.get(gid100_col, ""))
    
    if gid100 in id100map:
        geom_index = id100map[gid100]
        geom100 = geoms100[geom_index]

        if IS_TEST_MODE:
            print(f"📍 Found geometry for GID {gid100} at index {geom_index}")

        # Reproject to match raster CRS
        project = Transformer.from_crs("EPSG:4326", tif.crs, always_xy=True).transform
        geom_proj = transform(project, geom100)

        # Mask and extract land cover values
        try:
            out_image, _ = mask(tif, [geom_proj], crop=True)
            values = np.array(out_image).flatten()
            if tif.nodata is not None:
                values = values[values != tif.nodata]
            values = values[values != 0]

            if len(values):
                mode_val = np.bincount(values).argmax()
                if IS_TEST_MODE:
                    print(f"🌾 Masked land cover for GID {gid100}: {mode_val}")
        except Exception as e:
            if IS_TEST_MODE:
                print(f"❌ Masking failed: {e}")

        # Final assignment
        if mode_val is not None:
            result[f"CropScape_100m_{year}_Q1"] = int(mode_val)

    else:
        if IS_TEST_MODE:
            print(f"❌ GID {gid100} not valid (not in id100map)")
    
    # Reuse for Q2–Q4
    for Q in ['Q2', 'Q3', 'Q4']:
        gid_q_col = f"100m_gridID_location_{year}_{Q}"
        gid_q = str(grid_info.get(gid_q_col, ""))

        if gid_q == gid100 and mode_val is not None:
            if IS_TEST_MODE:
                print(f"🌀 {gid_q_col} same as Q1. Reusing land cover {mode_val}")
            result[f"CropScape_100m_{year}_{Q}"] = int(mode_val)
            continue

        if gid_q in id100map:
            geom_index_q = id100map[gid_q]
            geom_q = geoms100[geom_index_q]

            if IS_TEST_MODE:
                print(f"📍 Found geometry for GID {gid_q} at index {geom_index_q}")

            # Reproject + mask as before
            project = Transformer.from_crs("EPSG:4326", tif.crs, always_xy=True).transform
            geom_proj_q = transform(project, geom_q)

            mode_val_q = None
            try:
                out_image, _ = mask(tif, [geom_proj_q], crop=True)
                values = np.array(out_image).flatten()
                if tif.nodata is not None:
                    values = values[values != tif.nodata]
                values = values[values != 0]
                if len(values):
                    mode_val_q = np.bincount(values).argmax()
                    if IS_TEST_MODE:
                        print(f"🌾 Masked land cover for GID {gid_q}: {mode_val_q}")
            except Exception as e:
                if IS_TEST_MODE:
                    print(f"❌ Masking failed for GID {gid_q}: {e}")

            if mode_val_q is not None:
                result[f"CropScape_100m_{year}_{Q}"] = int(mode_val_q)

        else:
            if IS_TEST_MODE:
                print(f"❌ GID {gid_q} not valid (not in id100map)")

    return {"sensor_index": row["sensor_index"], **result}

def idw_interpolation(df, max_distance_km=1.0, power=2):
    EARTH_RADIUS_KM = 6371.0
    filled_columns = []

    # Identify all CropScape columns with nulls
    cropscape_cols = [col for col in df.columns if col.startswith("CropScape_") and df[col].isnull().any()]
    if not cropscape_cols:
        msg = "✅ No CropScape nulls to fill. Skipping IDW interpolation."
        print(msg)
        log_step("STEP 4: IDW Interpolation", msg)
        return df

    print(f"🔍 Found {len(cropscape_cols)} columns with missing values.")

    for col in cropscape_cols:
        suffix = col.split("CropScape_")[-1]
        loc_col = f"location_{'_'.join(suffix.split('_')[1:])}"

        if loc_col not in df.columns:
            msg = f"⚠️ Skipping {col} — missing location column: {loc_col}"
            print(msg)
            log_step("STEP 4: IDW Interpolation", msg)
            continue

        df_valid = df[df[col].notnull() & df[loc_col].notnull()].copy()
        df_null = df[df[col].isnull() & df[loc_col].notnull()].copy()

        if df_valid.empty or df_null.empty:
            msg = f"⚠️ Skipping {col} — insufficient valid or null entries."
            print(msg)
            log_step("STEP 4: IDW Interpolation", msg)
            continue

        # Unpack valid coords
        coords_valid = np.radians(np.array([
            tuple(map(float, loc.strip("()").split(","))) if isinstance(loc, str)
            else tuple(loc) if isinstance(loc, (tuple, list)) and len(loc) == 2
            else None
            for loc in df_valid[loc_col]
            if loc and (
                (isinstance(loc, str) and loc.startswith("(") and loc.endswith(")")) or
                (isinstance(loc, (tuple, list)) and len(loc) == 2)
            )
        ]))

        coords_null = np.radians(np.array([
            tuple(map(float, loc.strip("()").split(","))) if isinstance(loc, str)
            else tuple(loc) if isinstance(loc, (tuple, list)) and len(loc) == 2
            else None
            for loc in df_null[loc_col]
            if loc and (
                (isinstance(loc, str) and loc.startswith("(") and loc.endswith(")")) or
                (isinstance(loc, (tuple, list)) and len(loc) == 2)
            )
        ]))

        values_valid = df_valid[col].values

        tree = BallTree(coords_valid, metric='haversine')
        dists, idxs = tree.query_radius(coords_null, r=max_distance_km / EARTH_RADIUS_KM, return_distance=True, sort_results=True)

        estimates = []
        filled_count = 0
        for i, neighbors in enumerate(idxs):
            if len(neighbors) == 0:
                estimates.append(np.nan)
                continue

            # make sure neighbors is an integer ndarray
            neigh_idx = np.asarray(neighbors, dtype=int)
            distances = np.asarray(dists[i], dtype=float) * EARTH_RADIUS_KM
            weights = 1 / np.power(distances, power)
            weights /= weights.sum()
            neighbor_vals = values_valid[neigh_idx]
            estimates.append(np.dot(weights, neighbor_vals))
            filled_count += 1

        df.loc[df[col].isnull() & df[loc_col].notnull(), col] = pd.Series(np.round(estimates), dtype="Int64")
        if filled_count > 0:
            msg = f"✅ IDW filled {filled_count} missing values in {col}"
            print(msg)
            log_step("STEP 4: IDW Interpolation", msg)
            filled_columns.append(col)
        else:
            msg = f"⚠️ No neighbors found for any missing values in {col} — still null"
            print(msg)
            log_step("STEP 4: IDW Interpolation", msg)

    if filled_columns:
        print(f"✅ Interpolated CropScape columns: {filled_columns}")
    else:
        print("⚠️ No CropScape values were interpolated.")

    return df

def enrich_cropscape():
    """STEP 4: Enrich sensors with CropScape land-cover data."""
    global chunk_index, tree100, geoms100, id100map
    global loaded_chunk, _tif_cache
    start_time = datetime.now()
    log_step("STEP 4: CropScape Enrichment", "🚀 Start", start_time=start_time)
    
    df = load_sensor_data()
    if IS_TEST_MODE:
        df = df.head(5) # Use only 5 rows in test mode
        print("🔬 TEST MODE: Using first 5 rows only")

    lookup = create_cropscape_lookup()
    if not lookup:
        print("❌ No valid CropScape files found. Skipping enrichment.")
        return
    else:
        print(f"📥 Found {len(lookup)} valid CropScape files.")

    if IS_TEST_MODE:
        print("🔬 TEST MODE: Verifying TIFF loading for first 2 years...")
        for y in sorted(lookup.keys())[:2]:
            tif = get_tif_for_year(y, lookup)
            print(f"✅ Year {y} loaded. Bounds: {tif.bounds}")

    # === Ensure 100m Grid Index is Built ===
    if DO_100M_CROPSCAPE:
        if tree100 is None or geoms100 is None or id100map is None:
            print("📦 Building 100m grid index (in-memory from JSON)...")
            build_100m_index()
        else:
            print("✅ 100m grid index already loaded.")

    # === Ensure 3m Custom Chunk Index is Built ===
    if not chunk_index:
        index_path = ACTIVE_GRID_DIR / f"{STEP_custom}m_chunk_index.json"
        if index_path.exists():
            print("📦 Loading custom grid chunk index from disk...")
            with open(index_path, "r") as f:
                chunk_index = json.load(f)
        else:
            print("🧱 Custom grid index file not found. Rebuilding from chunks...")
            build_custom_chunk_index()

            # 💾 Save it so workers don’t need to rebuild later
            index_path = ACTIVE_GRID_DIR / f"{STEP_custom}m_chunk_index.json"
            with open(index_path, "w") as f:
                json.dump(chunk_index, f)
    else:
        print("✅ Custom grid chunk index already loaded.")

    # === Process each year ===
    # Create the pools once (to avoid Windows “spawn” overhead per year)
    custom_pool = Pool(processes=NUM_CORES)
    if DO_100M_CROPSCAPE:
        pool_100m = Pool(processes=NUM_CORES, initializer=load_100m_grid_data)


    for year in year_range:
        expected_cols = [f"CropScape_{STEP_custom}m_{year}_Q{q}" for q in range(1, 5)]
        for col in expected_cols:
            if col not in df.columns:
                df[col] = np.nan  # or some default value
        print(f"\n📅 Processing year {year}…")

        # 1) CUSTOM grid enrichment (3 m)
        custom_fn = partial(land_cover_worker_custom, year=year, lookup=lookup)

        # build mask: any quarter where the sensor exists & the CropScape cell is still null
        loc_cols  = [f"location_{year}_Q{i}"               for i in range(1,5)]
        crop_cols = [f"CropScape_{STEP_custom}m_{year}_Q{i}" for i in range(1,5)]
        mask = np.zeros(len(df), dtype=bool)
        for loc_col, crop_col in zip(loc_cols, crop_cols):
            mask |= (df[loc_col] != "NOT_CREATED") & df[crop_col].isna()

        rows_to_process = [row for _, row in df.loc[mask].iterrows()]
        if IS_TEST_MODE:
            print(f"🧪 {len(rows_to_process)} rows to custom-enrich for {year}")

        # choose a reasonable chunksize to amortize IPC overhead
        chunksz = max(1, len(rows_to_process) // (NUM_CORES * 4))
        results_custom = list(tqdm(
            custom_pool.imap_unordered(custom_fn, rows_to_process, chunksize=chunksz),
            total=len(rows_to_process),
            desc=f"🌾 Custom {STEP_custom}m {year}",
            dynamic_ncols=True
        ))

        # merge custom results back in place
        df_custom = pd.DataFrame(results_custom)
        df = pd.merge(
            df,
            df_custom,
            on="sensor_index",
            how="left",
            suffixes=("", "_new")
        )
        for col in df_custom.columns:
            if col == "sensor_index":
                continue
            newcol = f"{col}_new"
            df[col] = df[col].fillna(df[newcol])
        df.drop(columns=[c for c in df.columns if c.endswith("_new")], inplace=True)


        # 2) OPTIONAL 100 m enrichment
        if DO_100M_CROPSCAPE:
            enforce_ram_limit()  # Free memory before loading 100m JSON
            fn100 = partial(land_cover_worker_100m, year=year, lookup=lookup)

            loc100_cols  = [f"location_{year}_Q{i}"               for i in range(1,5)]
            crop100_cols = [f"CropScape_100m_{year}_Q{i}"         for i in range(1,5)]
            mask100 = np.zeros(len(df), dtype=bool)
            for loc_col, crop_col in zip(loc100_cols, crop100_cols):
                mask100 |= (df[loc_col] != "NOT_CREATED") & df[crop_col].isna()

            rows100 = [row for _, row in df.loc[mask100].iterrows()]
            if IS_TEST_MODE:
                print(f"🧪 {len(rows100)} rows to 100 m-enrich for {year}")

            chunksz100 = max(1, len(rows100) // (NUM_CORES * 4))
            results_100m = list(tqdm(
                pool_100m.imap_unordered(fn100, rows100, chunksize=chunksz100),
                total=len(rows100),
                desc=f"🌾 100m {year}",
                dynamic_ncols=True
            ))

            df_100m = pd.DataFrame(results_100m)
            df = pd.merge(
                df,
                df_100m,
                on="sensor_index",
                how="left",
                suffixes=("", "_new")
            )
            for col in df_100m.columns:
                if col == "sensor_index":
                    continue
                df[col] = df[col].fillna(df[f"{col}_new"])
            df.drop(columns=[c for c in df.columns if c.endswith("_new")], inplace=True)

    # close and join pools once all years are done
    custom_pool.close()
    custom_pool.join()
    if DO_100M_CROPSCAPE:
        pool_100m.close()
        pool_100m.join()


    # === Save pre-IDW CSV ===
    PRE_IDW_CSV = ACTIVE_OUT_DIR / "los_angeles_sensor_locations_2020_2025_post_250m_grid_pre_IDW.csv"
    df = df.drop(columns=["timestamp_dt"], errors="ignore")
    df.to_csv(PRE_IDW_CSV, index=False)
    print(f"💾 Saved pre-interpolation data to {PRE_IDW_CSV}")

# ─── REORDER DF COLUMNS -────────────────────────────────────────────────────────

def dynamic_reorder_and_save(df, out_path):
    """
    Reorders columns so that:
    1. Static columns ['sensor_index', 'type_changed'] come first.
    2. For each quarter YYYY_Q#, columns are grouped:
       [location_Q, area_Q, type_Q] +
       sorted([<custom>m_gridID_location_Q]) +
       [100m_gridID_location_Q] +
       sorted([CropScape_<custom>m_Q]) +
       [CropScape_100m_Q]
    """
    static_cols = ['sensor_index', 'type_changed']
    df_cols = list(df.columns)

    # 1) Find all quarters based on location columns
    quarters = sorted([
        col.replace("location_", "") for col in df_cols if col.startswith("location_")
    ])

    # 2) Identify all custom gridID prefixes (e.g. "3m", "20m", etc.)
    all_grid_prefixes = {
        m.group(1)
        for col in df_cols
        for m in [re.match(r"^(\d+m)_gridID_location_.*$", col)]
        if m
    }
    sorted_custom_prefixes = sorted(all_grid_prefixes, key=lambda x: int(x[:-1]))

    new_order = static_cols.copy()

    for q in quarters:
        # Core per-quarter columns
        new_order += [
            f"location_{q}",
            f"area_{q}",
            f"type_{q}",
        ]

        # Custom gridID columns
        for p in sorted_custom_prefixes:
            col = f"{p}_gridID_location_{q}"
            if col in df_cols:
                new_order.append(col)

        # 100m gridID
        col_100m = f"100m_gridID_location_{q}"
        if col_100m in df_cols:
            new_order.append(col_100m)

        # Custom CropScape columns (note the underscore)
        for p in sorted_custom_prefixes:
            col = f"CropScape_{p}_{q}"
            if col in df_cols:
                new_order.append(col)

        # 100m CropScape (with underscore)
        col_100m_cs = f"CropScape_100m_{q}"
        if col_100m_cs in df_cols:
            new_order.append(col_100m_cs)

    # 3) Anything left goes at the end
    leftovers = [c for c in df_cols if c not in new_order]

    # 4) Dedupe and finalize
    seen = set()
    full_order = []
    for col in (new_order + leftovers):
        if col not in seen:
            seen.add(col)
            full_order.append(col)

    # 5) Reorder, save, and return
    df = df[full_order]
    df = df.drop(columns=["timestamp_dt"], errors="ignore")
    df.to_csv(out_path, index=False)
    print(f"✅ Reordered and saved to {out_path!r}")
    return df

# ─── MAIN ────────────────────────────────────────────────────────────────────────

# ─── preflight logic test only ─────────────────────────────────────────────
#if __name__ == "__main__":
#    from multiprocessing import freeze_support
#    freeze_support()

#    print("\n=== Running lightweight logic precheck ===")
#    all_passed = True
#    if not test_pipeline_inputs():
#        print("❌ test_pipeline_inputs() failed.")
#        all_passed = False

#    if not test_cropscape_enrichment():
#        print("❌ test_cropscape_enrichment() failed.")
#        all_passed = False

#    if not test_custom_grid():
#        print("❌ test_custom_grid() failed.")
#        all_passed = False

#    if all_passed:
#        print("✅ All preflight tests passed.")
#    else:
#        print("❌ One or more preflight tests failed.")

# ─── step 1 only ─────────────────────────────────────────────────────────────
#if __name__ == "__main__":
#    from multiprocessing import freeze_support

#    freeze_support()

#    # STEP 1: build & save the 100 m grid
#    print("\n=== STEP 1: Building 100 m grid ===")
#    build_and_save_100m_grid()
#    print("🎉 STEP 1 complete!")

# ─── step 2 only ─────────────────────────────────────────────────────────────
if __name__ == "__main__":
    from multiprocessing import freeze_support

    freeze_support()

    # STEP 2: build & chunk the 3 m grid
    print("\n=== STEP 2: Building and chunking custom m grid ===")
    build_and_chunk_custom_grid()
    print("🎉 STEP 2 complete!")

# ─── step 3 only ─────────────────────────────────────────────────────────────
if __name__ == "__main__":
    from multiprocessing import freeze_support

    freeze_support()

    # STEP 3: enrich sensors with those grid IDs
    print("\n=== STEP 3: Enriching sensors ===")
    enrich_sensors()
    print("🎉 STEP 3 complete!")

# ─── step 4 only ─────────────────────────────────────────────────────────────

if __name__ == "__main__":
    from multiprocessing import freeze_support

    freeze_support()

    # STEP 4: CropScape enrichment only
    print("\n=== STEP 4: CropScape enrichment ===")
    #IS_TEST_MODE = False  # Toggle as needed
    set_active_paths()

    enrich_cropscape()
    print("🎉 STEP 4 complete!")

# ─── STEP 5: IDW Interpolation Only ───────────────────────────────────────
if __name__ == "__main__":
    from multiprocessing import freeze_support
    freeze_support()
    set_active_paths()

    # load the CSV that enrich_cropscape() just saved…
    PRE_IDW_CSV = ACTIVE_OUT_DIR / "los_angeles_sensor_locations_2020_2025_post_250m_grid_pre_IDW.csv"
    df = pd.read_csv(PRE_IDW_CSV)

    # run your IDW interpolation…
    df = idw_interpolation(df)

    # then save back out (this will overwrite the “final” ENRICHED_CSV)
    df = df.drop(columns=["timestamp_dt"], errors="ignore")
    df.to_csv(ACTIVE_OUT_DIR / "los_angeles_sensor_locations_2020_2025_post_250m_grid_post_IDW.csv", index=False)
    print("🎉 STEP 5 complete!")

# ─── STEP 6: FINAL REORDER & SAVE ─────────────────────────────────────────────
if __name__ == "__main__":
    from multiprocessing import freeze_support
    freeze_support()
    set_active_paths()

    print("\n=== Reordering final CSV columns ===")
    # read the file you wrote in STEP 5:
    POST_IDW_CSV = ACTIVE_OUT_DIR / "los_angeles_sensor_locations_2020_2025_post_250m_grid_post_IDW.csv"
    # define your final output name:
    FINAL_CSV    = ACTIVE_OUT_DIR / "los_angeles_sensor_locations_2020_2025_post_250m_grid_final.csv"

    df = pd.read_csv(POST_IDW_CSV)
    dynamic_reorder_and_save(df, FINAL_CSV)

    print(f"🎉 Final CSV columns reordered and saved to {FINAL_CSV}")