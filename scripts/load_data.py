"""Download nflverse 2026 play-by-play and load it into a local DuckDB file.

Run from the nfl-scouting/ folder:
    python scripts/load_data.py            # always downloads the latest file (what the weekly job uses)
    python scripts/load_data.py --cached   # reuse the parquet already in data/ (offline / quick rerun)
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
PARQUET = DATA_DIR / f"play_by_play_{SEASON}.parquet"
DB_PATH = DATA_DIR / "nfl.duckdb"
URL = ("https://github.com/nflverse/nflverse-data/releases/download/"
       f"pbp/play_by_play_{SEASON}.parquet")


def download(use_cache=False):
    """Fetch the parquet file. nflverse updates it during the season, so by default we always re-download."""
    DATA_DIR.mkdir(exist_ok=True)
    if use_cache and PARQUET.exists():
        print(f"Using cached {PARQUET.name}")
        return
    print(f"Downloading {URL} ...")
    req = urllib.request.Request(URL, headers={"User-Agent": "nfl-scouting-learning-project"})
    tmp = PARQUET.with_suffix(".parquet.tmp")
    with urllib.request.urlopen(req) as resp, open(tmp, "wb") as f:
        f.write(resp.read())
    tmp.replace(PARQUET)   # only replace the old file once the new one fully downloaded
    print(f"Saved {PARQUET.stat().st_size / 1e6:.1f} MB")


def load():
    """Copy the parquet into a DuckDB table called `pbp` (one row per play)."""
    con = duckdb.connect(str(DB_PATH))
    con.execute(
        f"CREATE OR REPLACE TABLE pbp AS SELECT * FROM read_parquet('{PARQUET.as_posix()}')"
    )
    rows, cols = con.execute(
        "SELECT count(*), (SELECT count(*) FROM information_schema.columns WHERE table_name='pbp') FROM pbp"
    ).fetchone()
    print(f"Loaded table pbp: {rows:,} rows x {cols} columns -> {DB_PATH.name}")
    con.close()


if __name__ == "__main__":
    try:
        download(use_cache="--cached" in sys.argv)
    except Exception as e:  # network error, 404, etc.
        print(f"Download failed: {e}", file=sys.stderr)
        sys.exit(1)
    load()
