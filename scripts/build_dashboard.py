"""Run the SQL files, export each result as CSV, and write output/dashboard.html.

Run from the nfl-scouting/ folder:  python scripts/build_dashboard.py
(Run scripts/load_data.py first so data/nfl.duckdb exists.)
"""
import json
from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parent.parent
SQL_DIR = ROOT / "sql"
OUT_DIR = ROOT / "output"
CSV_DIR = OUT_DIR / "csv"
DB_PATH = ROOT / "data" / "nfl.duckdb"
TEMPLATE = Path(__file__).resolve().parent / "dashboard_template.html"

# Team abbreviation (nflverse style) -> (full name, accent color).
# Colors are primary team colors, nudged darker where the real one is too light to read on white.
TEAMS = {
    "ARI": ("Arizona Cardinals", "#97233F"), "ATL": ("Atlanta Falcons", "#A71930"),
    "BAL": ("Baltimore Ravens", "#241773"), "BUF": ("Buffalo Bills", "#00338D"),
    "CAR": ("Carolina Panthers", "#0085CA"), "CHI": ("Chicago Bears", "#C83803"),
    "CIN": ("Cincinnati Bengals", "#FB4F14"), "CLE": ("Cleveland Browns", "#FF3C00"),
    "DAL": ("Dallas Cowboys", "#003594"), "DEN": ("Denver Broncos", "#FB4F14"),
    "DET": ("Detroit Lions", "#0076B6"), "GB": ("Green Bay Packers", "#203731"),
    "HOU": ("Houston Texans", "#A71930"), "IND": ("Indianapolis Colts", "#002C5F"),
    "JAX": ("Jacksonville Jaguars", "#006778"), "KC": ("Kansas City Chiefs", "#E31837"),
    "LA": ("Los Angeles Rams", "#003594"), "LAC": ("Los Angeles Chargers", "#0080C6"),
    "LV": ("Las Vegas Raiders", "#565A5C"), "MIA": ("Miami Dolphins", "#008E97"),
    "MIN": ("Minnesota Vikings", "#4F2683"), "NE": ("New England Patriots", "#C60C30"),
    "NO": ("New Orleans Saints", "#9F8958"), "NYG": ("New York Giants", "#0B2265"),
    "NYJ": ("New York Jets", "#125740"), "PHI": ("Philadelphia Eagles", "#004C54"),
    "PIT": ("Pittsburgh Steelers", "#E0A100"), "SEA": ("Seattle Seahawks", "#4E9A1F"),
    "SF": ("San Francisco 49ers", "#AA0000"), "TB": ("Tampa Bay Buccaneers", "#D50A0A"),
    "TEN": ("Tennessee Titans", "#4B92DB"), "WAS": ("Washington Commanders", "#5A1414"),
}

# result key in the dashboard JSON -> SQL file
QUERIES = {
    "dd": "02_down_distance_tendencies",
    "pd": "03_pass_direction_depth",
    "rz": "04_red_zone",
    "fd": "05_fourth_down",
    "eff": "06_efficiency_vs_league",
    "summary": "07_team_summary",
    # defense (grouped by the team on defense)
    "ddD": "08_def_down_distance",
    "pdD": "09_def_pass_run_direction",
    "rzD": "10_def_red_zone",
    "fdD": "11_def_fourth_down",
    "effD": "12_def_efficiency_vs_league",
    # positions (offense): individual players, and each team's position group
    "posP": "13_offense_players",
    "posG": "14_offense_position_groups",
    # positions (defense)
    "posPD": "15_defense_players",
    "posGD": "16_defense_position_groups",
    # offensive line (same columns as 13/14; the page merges them into the offense positions)
    "olP": "17_ol_players",
    "olG": "18_ol_group",
}


def main():
    if not DB_PATH.exists():
        raise SystemExit("data/nfl.duckdb not found - run scripts/load_data.py first.")
    CSV_DIR.mkdir(parents=True, exist_ok=True)
    con = duckdb.connect(str(DB_PATH))

    # 01 creates the `plays` view that the others read from.
    con.execute((SQL_DIR / "01_clean_plays.sql").read_text())
    print("01_clean_plays: views `plays`, `skill_plays`, `def_players` and `ol_players` created")

    data = {}
    for key, name in QUERIES.items():
        df = con.execute((SQL_DIR / f"{name}.sql").read_text()).df()
        df.to_csv(CSV_DIR / f"{name}.csv", index=False)
        data[key] = json.loads(df.to_json(orient="records"))  # NaN -> null
        print(f"{name}: {len(df)} rows -> output/csv/{name}.csv")

    last_week = con.execute("SELECT max(week) FROM plays").fetchone()[0]
    season = con.execute("SELECT max(season) FROM pbp WHERE season_type = 'REG'").fetchone()[0]
    neutral_pass = con.execute(
        "SELECT avg(is_dropback) FROM plays WHERE is_neutral").fetchone()[0]
    print(f"Sanity check: league neutral pass rate = {neutral_pass:.1%} (expect 55-62%)")
    if not 0.55 <= neutral_pass <= 0.62:
        raise SystemExit("Neutral pass rate outside 55-62% - check the filters in 01_clean_plays.sql.")

    payload = {
        "season": int(season),
        "lastWeek": int(last_week),
        "defaultTeam": "TEN",
        "teams": {k: {"name": v[0], "color": v[1]} for k, v in TEAMS.items()},
        **data,
    }
    # "</" inside a <script> block could end it early, so escape it.
    blob = json.dumps(payload, separators=(",", ":")).replace("</", "<\\/")
    html = TEMPLATE.read_text().replace("/*__DATA__*/null", blob)
    (OUT_DIR / "dashboard.html").write_text(html)
    print(f"Wrote output/dashboard.html ({len(html) / 1024:.0f} KB)")


if __name__ == "__main__":
    main()
