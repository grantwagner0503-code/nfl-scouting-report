"""Download nflverse 2026 data files and load each into a table in a local DuckDB file.

Run from the nfl-scouting/ folder:
    python scripts/load_data.py            # always downloads the latest files (what the weekly job uses)
    python scripts/load_data.py --cached   # reuse the files already in data/ (offline / quick rerun)
Set NFL_SEASON=2027 (for example) to load a different season.
"""
import os
import sys
import urllib.request
from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = ROOT / "data"
SEASON = int(os.environ.get("NFL_SEASON", 2026))
DB_PATH = DATA_DIR / "nfl.duckdb"
BASE_URL = "https://github.com/nflverse/nflverse-data/releases/download"

# DuckDB table name -> file in an nflverse release ("<release>/<file>").
# To add a dataset later (snap counts, PFR stats...), add one line here.
SOURCES = {
    "pbp": f"pbp/play_by_play_{SEASON}.parquet",       # one row per play
    "rosters": f"rosters/roster_{SEASON}.parquet",      # one row per player: position, team, ids
    "snap_counts": f"snap_counts/snap_counts_{SEASON}.parquet",     # one row per player per game: snaps played
    "pfr_def": f"pfr_advstats/advstats_week_def_{SEASON}.parquet",  # Pro Football Reference: pressures, coverage...
    "pfr_pass": f"pfr_advstats/advstats_week_pass_{SEASON}.parquet",  # PFR, per QB per game: times pressured/sacked
    "pfr_rush": f"pfr_advstats/advstats_week_rush_{SEASON}.parquet",  # PFR, per rusher per game: yards before contact
    # Master ID map (every player, all seasons). Bridges PFR ids <-> play-by-play (GSIS) ids where the
    # season roster is missing them (e.g. 2026 rosters have no PFR id for offensive linemen).
    "players": "players/players.parquet",
}


def download(release_file, use_cache=False):
    """Fetch one parquet file. nflverse updates files during the season, so by default we always re-download."""
    DATA_DIR.mkdir(exist_ok=True)
    path = DATA_DIR / Path(release_file).name
    if use_cache and path.exists():
        print(f"Using cached {path.name}")
        return path
    url = f"{BASE_URL}/{release_file}"
    print(f"Downloading {url} ...")
    req = urllib.request.Request(url, headers={"User-Agent": "nfl-scouting-learning-project"})
    tmp = path.with_suffix(".parquet.tmp")
    with urllib.request.urlopen(req) as resp, open(tmp, "wb") as f:
        f.write(resp.read())
    tmp.replace(path)   # only replace the old file once the new one fully downloaded
    print(f"Saved {path.name} ({path.stat().st_size / 1e6:.1f} MB)")
    return path


def load(table, path):
    """Copy a parquet file into a DuckDB table (replacing last week's copy)."""
    con = duckdb.connect(str(DB_PATH))
    con.execute(f"CREATE OR REPLACE TABLE {table} AS SELECT * FROM read_parquet('{path.as_posix()}')")
    rows, cols = con.execute(
        f"SELECT count(*), (SELECT count(*) FROM information_schema.columns WHERE table_name='{table}') FROM {table}"
    ).fetchone()
    print(f"Loaded table {table}: {rows:,} rows x {cols} columns -> {DB_PATH.name}")
    con.close()


if __name__ == "__main__":
    use_cache = "--cached" in sys.argv
    # Download everything first, so a failed download leaves the database untouched.
    paths = {}
    for table, release_file in SOURCES.items():
        try:
            paths[table] = download(release_file, use_cache)
        except Exception as e:  # network error, 404, etc.
            print(f"Download failed for {release_file}: {e}", file=sys.stderr)
            sys.exit(1)
    for table, path in paths.items():
        load(table, path)
