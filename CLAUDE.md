# NFL Scouting Report Dashboard

## Who this is for
This is a learning project for an aspiring sports data analyst who is building SQL and Tableau skills ahead of an NFL fellowship application, with the Tennessee Titans as the target.
Work as a **tutor and pair programmer**, not a ghostwriter:
- Before each major step, explain in 1–2 sentences what you're about to do and why.
- Comment every SQL query so a beginner can follow it.
- After building something, point out one or two things the user should try changing themselves.

## Goal
Build an interactive scouting report for **any NFL team**, using 2026 regular-season play-by-play data.
The user picks a team from a dropdown and sees that team's offensive tendencies and efficiency, compared with the league average.
The page should open on the **Tennessee Titans**.

## Tech stack
- **Language:** Python 3
- **Database:** DuckDB (a local, file-based SQL database, so no server is needed)
- **Data source:** nflverse play-by-play (free and public)
  - URL: `https://github.com/nflverse/nflverse-data/releases/download/pbp/play_by_play_2026.parquet`
  - If that download fails, try `pip install nflreadpy` and load the 2026 season through it.
- **Output:** a single self-contained `dashboard.html` file, using Chart.js from a CDN, with the data embedded as JSON so it works offline once opened.

## Project structure
```
nfl-scouting/
├── CLAUDE.md
├── data/               # raw parquet + nfl.duckdb (gitignored)
├── sql/                # one .sql file per metric, numbered in run order
│   ├── 01_clean_plays.sql
│   ├── 02_down_distance_tendencies.sql
│   ├── 03_pass_direction_depth.sql
│   ├── 04_red_zone.sql
│   ├── 05_fourth_down.sql
│   └── 06_efficiency_vs_league.sql
├── scripts/
│   ├── load_data.py     # download parquet → load into DuckDB
│   └── build_dashboard.py  # run the SQL files → export JSON → write dashboard.html
├── output/
│   ├── dashboard.html
│   └── csv/             # each query result as CSV (ready to import into Tableau later)
└── README.md
```
Keep the SQL in `.sql` files, not buried in Python strings. The SQL is the skill being showcased.

## Data rules (apply in 01_clean_plays.sql as a view called `plays`)
- Regular season only: `season_type = 'REG'`
- Real offensive plays only: `play_type IN ('pass','run')`
- Exclude kneels and spikes: `qb_kneel = 0 AND qb_spike = 0`
- Keep useful columns: `game_id, week, posteam, defteam, down, ydstogo, yardline_100, play_type, pass_length, pass_location, run_location, epa, success, wp, half_seconds_remaining, score_differential`
- **Neutral situations** (use these for run/pass tendencies so garbage time doesn't skew results): `wp BETWEEN 0.20 AND 0.80 AND half_seconds_remaining > 120`

## Dashboard sections
1. **Header:** team name, a team-colored accent, record if easily available, and the number of games and plays in the sample.
2. **Key takeaways:** 3–4 auto-generated plain-English bullets, e.g. "Run on 3rd & short 68% of the time (league: 52%)". Generate them from the largest gaps between the team and the league.
3. **Run/pass by down & distance:** downs 1–3 × distance buckets (short 1–3, medium 4–6, long 7+). Show the pass rate for the team and the league side by side. Use neutral situations only.
4. **Pass direction & depth:** short or deep × left, middle or right. Show share of passes and EPA per attempt.
5. **Run direction:** left, middle or right. Show share and EPA per carry.
6. **Red zone** (`yardline_100 <= 20`): pass rate, EPA per play, success rate.
7. **4th down:** go-for-it rate by distance bucket, compared with the league. Note: this section needs a separate query on all 4th-down snaps, including `punt` and `field_goal` play types, not just the `plays` view.
8. **Efficiency vs. league:** EPA per play and success rate for passes and runs, with the team's league rank out of 32.

## Design
- Clean and professional, like a front-office report rather than a fan site.
- Dark navy header, white cards, one accent color.
- Use the team's primary color as the accent when switching teams. A small hardcoded map of team colors is fine.
- Desktop-first, but it shouldn't break on a laptop screen.
- Every chart gets a one-line caption that says what it means.
- Small footer: "Data: nflverse play-by-play, 2026 regular season through Week X."

## Definitions to explain to the user (add these to the README too)
- **EPA (Expected Points Added):** how much a play changed the offense's expected points. Positive is good.
- **Success rate:** share of plays with positive EPA.
- **Neutral situation:** game still competitive and not the end of a half, so play-calling reflects real tendencies.

## Done when
- `python scripts/load_data.py && python scripts/build_dashboard.py` runs cleanly from scratch.
- `output/dashboard.html` opens in a browser, defaults to the Titans, and switches between all 32 teams.
- Each SQL file runs on its own in DuckDB, and its CSV is in `output/csv/`.
- The README explains the project in a few short paragraphs, plus a "What I'd tell the coaching staff" section with 3 bullets on the Titans.
- Sanity check: league-wide pass rate in neutral situations should land roughly between 55% and 62%. If it doesn't, the filters are probably wrong, so investigate before moving on.

---

# Current status (read this first)

The project is **built and working**. The spec above is the original brief; where it differs from this section, this section wins.

## What exists
- Full pipeline: `scripts/load_data.py` (downloads latest nflverse data into DuckDB) then `scripts/build_dashboard.py` (runs the SQL, writes CSVs, builds `output/dashboard.html`).
- **Departed players (amber rows)**: `13`, `15` and `17` (and the `def_players` / `ol_players` views) carry `current_team` and `roster_status` from each player's latest roster week. The template marks a row amber, with a badge reading "now with X" (or "released" / "retired" for CUT / RET status), and sorts those rows to the bottom of the table. The caption explains the color only when such a row is shown. Players stay on the old team's table because those stats came from there.
- **Position breakdown is section 2 on both tabs** (moved up from the bottom; sections renumbered 1-8).
- **Offensive line (OL button, Offense tab)** — Phase 3: group card from `18_ol_group.sql` (pressure rate allowed from PFR `pfr_pass.times_pressured` / pbp dropbacks, sack rate, PFR `pfr_rush` yards before contact, stuffed runs, OL penalties per 100 snaps, top-5 snap share as style); player table from `17_ol_players.sql` (penalties, holds, false starts per 100 snaps; snap share as style). `ol_players` view in `01`. 2026 rosters have NO pfr_id for OL, so the `players` master table (loaded as `players`) bridges PFR id -> GSIS id. The page merges `olP`/`olG` into `posP`/`posG` at startup; `PLAYER_METRICS` lets the OL table show different stats than its group card.
- **Position breakdown (Defense tab)** — Phase 2: DL / EDGE / LB / CB / S. `load_data.py` also loads `snap_counts` and `pfr_def` (PFR weekly defensive charting). `def_players` view in `01` joins snaps (base) + PFR stats (same PFR id + team) + play-by-play TFL/passes defended (via roster pfr_id -> gsis_id); 99.7% of defensive snaps link to the roster, unmatched players fall back to the snap-count position. EDGE = DE + OLBs with pressures >= targets. Qualify at 250 snaps. Passer rating allowed is computed from summed components. Queries `15_defense_players.sql` / `16_defense_position_groups.sql`. The template's `renderPos(side)` serves both tabs via `POS_SIDES`.
- **Position breakdown (Offense tab)** — Phase 1 of the position plan: QB/RB/WR/TE group bars (percentile vs. 31 teams, rank, league), auto strengths/weaknesses (judged stats at 70th+ / 30th-), and a player table with percentile badges. Data: `rosters` table (loaded by `load_data.py` via its `SOURCES` dict) → `skill_plays` view in `01` → `13_offense_players.sql` (players) and `14_offense_position_groups.sql` (groups). Metric list + direction (1 / -1 / 0 = style, never colored) lives in the SQL `metrics` CTE; display order/short labels in `POS_METRICS` / `SHORT` in the template.
- **Offense and Defense tabs** in the dashboard, driven by SQL files `02`-`06` (offense) and `08`-`12` (defense). `07_team_summary.sql` supplies the header (record, games, plays). Run direction lives inside `03_pass_direction_depth.sql`.
- **Live site:** https://grantwagner0503-code.github.io/nfl-scouting-report/ (repo `grantwagner0503-code/nfl-scouting-report`, public). `.github/workflows/update-dashboard.yml` rebuilds and publishes it every Tuesday 12:00 UTC and on every push to `main`. First run passed 2026-12-02. Package versions are pinned in `requirements.txt`.
- README has definitions, run steps, and "What I'd tell the coaching staff" for the Titans.

## Decisions already made (don't re-litigate)
- **Pass rate = dropbacks** (`is_dropback`, includes sacks and scrambles). `play_type = 'pass'` alone gives 54.5% neutral league pass rate, below the 55-62% sanity window; dropbacks give 57.4%. The build script fails if the rate leaves 55-62%.
- Pass direction/depth uses real passes only; run direction uses designed runs only (scrambles excluded).
- Defensive ranks: 1 = best defense (lowest EPA/success allowed; highest sack/takeaway rate).
- Takeaways only cite a gap when the sample clears a minimum size (the data is partial-season, ~11 games per team).
- **1st-down buckets are "1st & 10" and "1st & other"** (in `02` and `08`), because ~89% of neutral 1st downs are exactly 1st & 10. 2nd/3rd down keep short (1-3) / medium (4-6) / long (7+). 4th down (`05`, `11`) keeps short/medium/long.
- `load_data.py` re-downloads by default (`--cached` to reuse the file); `NFL_SEASON` env var changes the season.

## How to run (set up a venv first)
```
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
.venv/bin/python scripts/load_data.py && .venv/bin/python scripts/build_dashboard.py
open output/dashboard.html
```
`data/` and `.venv/` are git-ignored and are not in the zip you were sent; the commands above recreate them.

## Known gaps / ideas
- Charts verified on the live site 2026-12-02: all 13 draw on both tabs, team switching works, no console errors. (A local `file://` preview has no network, so Chart.js won't load there.)
- Shareable links: the address is `#TEAM-tab` (e.g. `#KC-def`, case-insensitive), updated on every team/tab switch and read on load; unknown values fall back to Titans/Offense.
- Workflow uses Node 24 action versions (checkout v7, setup-python v7 on Python 3.12, configure-pages v6, upload-pages-artifact v5, deploy-pages v5).
- Position plan is complete (offense incl. OL, defense). Possible add-ons: RB receiving, PFR drops / yards after contact, defensive takeaways in the position cards; `def_players` could also use the `players` table as its ID bridge (it currently links 99.7% via the roster).
- Page is ~2.3 MB raw but well under 200 KB gzipped (GitHub Pages serves gzip), so size is fine.
- Not built: a Tableau version (the CSVs in `output/csv/` are ready for it).

## Working style
Keep tutoring mode: explain each step in 1-2 sentences, comment every SQL query, and end by suggesting one or two things to change. Keep SQL in `.sql` files, not Python strings.
