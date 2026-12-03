# NFL Scouting Report Dashboard

An interactive scouting report (offense and defense tabs) for any NFL team, built from 2026 regular-season play-by-play data. Pick a team from the dropdown and see its run/pass tendencies, passing and running direction, red-zone and 4th-down behavior, and efficiency, all compared with the league average. The **Defense** tab flips the view: what opponents call against the team, where they throw and run, how well it works, red-zone and 4th-down results, EPA allowed, sacks and takeaways. The page opens on the Tennessee Titans.

The project is a SQL showcase. All the analysis lives in plain, commented `.sql` files (one per metric); Python only loads the data, runs those files and writes the output. Data comes from [nflverse](https://github.com/nflverse/nflverse-data) (play-by-play, rosters, the players ID table, snap counts, and Pro Football Reference's advanced passing, rushing and defensive stats) and is stored in DuckDB, a local file-based database that needs no server.

## Run it

```bash
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
.venv/bin/python scripts/load_data.py        # download parquet -> data/nfl.duckdb
.venv/bin/python scripts/build_dashboard.py  # run SQL -> output/csv/*.csv + output/dashboard.html
open output/dashboard.html
```

Charts use Chart.js from a CDN, so you need an internet connection the first time the page loads. The data itself is embedded in the HTML.

## What's in the folder

| Path | What it does |
|---|---|
| `sql/01_clean_plays.sql` | Builds the `plays` view (real run/pass plays, no kneels/spikes, with `is_neutral` and `is_dropback` flags) and the `skill_plays` view (one row per QB dropback, designed carry and target, tagged with the player's roster position), the `def_players` view (one row per defender per team: snaps, Pro Football Reference charting and play-by-play credits, joined through the roster), and the `ol_players` view (one row per offensive lineman: snaps and penalties). **Run this first**; the others read from it. |
| `sql/02_down_distance_tendencies.sql` | Pass rate by down and distance (neutral situations). |
| `sql/03_pass_direction_depth.sql` | Short/deep x left/middle/right passing, and run direction: share and EPA. |
| `sql/04_red_zone.sql` | Pass rate, EPA and success rate inside the 20. |
| `sql/05_fourth_down.sql` | Go-for-it rate by distance, using raw `pbp` so punts and field goals count. |
| `sql/06_efficiency_vs_league.sql` | EPA/play and success rate for passes and runs, with league ranks. |
| `sql/07_team_summary.sql` | Record, games and plays for the dashboard header. |
| `sql/08_def_down_distance.sql` | Defense: opponent pass rate faced by down and distance. |
| `sql/09_def_pass_run_direction.sql` | Defense: where opponents throw/run and the EPA allowed. |
| `sql/10_def_red_zone.sql` | Defense: red-zone EPA and success rate allowed. |
| `sql/11_def_fourth_down.sql` | Defense: how often opponents go for it on 4th down, and their conversion rate. |
| `sql/12_def_efficiency_vs_league.sql` | Defense: EPA/success allowed (pass, run, overall), sack and takeaway rates, with league ranks. |
| `sql/13_offense_players.sql` | Every QB, RB, WR and TE: stats plus a percentile vs. qualified players at his position. |
| `sql/14_offense_position_groups.sql` | Each team's QB/RB/WR/TE group vs. the other 31 teams: value, rank and percentile. |
| `sql/15_defense_players.sql` | Every defender (DL, EDGE, LB, CB, S): pass rush, tackling and coverage stats plus a percentile vs. qualified players in his group. |
| `sql/16_defense_position_groups.sql` | Each team's defensive position groups vs. the other 31 teams: value, rank and percentile. |
| `sql/17_ol_players.sql` | Offensive linemen: snaps, snap share and penalties per 100 snaps, with percentiles (the only individual OL stats public data supports). |
| `sql/18_ol_group.sql` | Each offensive line as a unit: pressure and sack rate allowed, yards before contact, stuffed runs, OL penalties, starting-five continuity. |
| `output/csv/` | Every query's result as CSV, ready to import into Tableau. |

Each result includes a `LEAGUE` row computed with the same logic as the team rows, so comparisons are like-for-like.

## Keeping it up to date (GitHub Pages)

`.github/workflows/update-dashboard.yml` rebuilds the dashboard from the latest nflverse data and publishes it. It runs every Tuesday at 12:00 UTC (after Monday Night Football), on every push to `main`, and on demand. If the download or any SQL fails, the job stops and the live site keeps its last good version.

One-time setup:
1. Make `nfl-scouting/` the root of a new GitHub repository and push it (`data/` and `.venv/` are git-ignored).
2. In the repo go to **Settings -> Pages** and set **Source** to **GitHub Actions**.
3. Open the **Actions** tab, choose **Update dashboard**, and click **Run workflow**. The first run publishes the page at `https://<your-username>.github.io/<repo-name>/`.

Notes:
- `python scripts/load_data.py` always downloads fresh data; add `--cached` to reuse the file in `data/`.
- For another season, set `NFL_SEASON` (for example `NFL_SEASON=2027`) when running the loader. The dashboard reads the season and latest week from the data.
- Scheduled workflows on GitHub can pause after 60 days without repo activity; re-enable them from the Actions tab if that happens.

## Definitions

- **EPA (Expected Points Added):** how much a play changed the offense's expected points. Positive is good.
- **Success rate:** share of plays with positive EPA.
- **Neutral situation:** the game is still competitive (win probability between 20% and 80%) and it isn't the end of a half (more than 120 seconds left), so play-calling reflects real tendencies rather than garbage time.
- **EPA / success rate allowed (defense):** the same measures, but for the plays an opponent ran against the defense. Lower is better, and rank 1 of 32 is the best defense.
- **Percentile (position breakdown):** the share of qualified players (or teams) at the same position that this one beats; 100 = best. Players qualify at 100+ dropbacks (QB), 60+ carries (RB), 30+ targets (WR) or 20+ targets (TE).
- **Defensive position groups:** DL = interior linemen (DT/NT); EDGE = defensive ends plus outside linebackers who pressure the QB more often than they're targeted in coverage; LB = inside and coverage linebackers; CB; S. Defenders qualify at 250+ snaps. Pass-rush and coverage numbers are charted by Pro Football Reference, so they involve some judgment.
- **Offensive line:** no public data grades individual blocking, so the line is rated as a unit on results it drives but doesn't fully control (a QB who holds the ball draws pressure; an RB's vision affects yards before contact). Individual linemen show only snaps and penalties.
- **Amber rows (player tables):** a player who is no longer with the team, because he was traded, signed elsewhere, released or retired. His current team comes from his latest roster week. His numbers cover only his games with the team you're viewing; he also appears normally under his new team if he has played enough there.
- **Yards before contact:** how far the ball carrier got before a defender first touched him, a common measure of run blocking.
- **Passer rating allowed:** the NFL passer rating formula applied to the throws where a defender was the target, computed from season totals.
- **CPOE (completion % over expected):** how much more often a QB completes passes than expected given how hard each throw was.
- **aDOT (average depth of target):** how far past the line of scrimmage passes travel. It describes a style (short vs. deep), not quality.
- **Pass rate (dropback):** share of plays where the QB dropped back to pass, including sacks and scrambles. nflverse labels scrambles as runs, but they began as pass plays. Counting only `play_type = 'pass'` gives 54.5% league-wide in neutral situations, while dropbacks give 57.4%, which sits inside the expected 55–62% range.

## Notes and caveats

- The data runs through **Week 12** (about 11 games per team), so samples are small, especially when sliced by down and distance. The dashboard shows play counts on hover and only cites a gap in the takeaways when the sample clears a minimum size.
- On 1st down, about 89% of snaps are exactly 1st & 10, so the down-and-distance charts split 1st down into "1st & 10" and "1st & other" (goal-to-go or after a penalty) instead of short/medium/long. 2nd and 3rd down use short (1-3), medium (4-6) and long (7+).
- Run direction excludes QB scrambles; pass direction excludes sacks and throws with no recorded target.

## What I'd tell the coaching staff (Titans, through Week 12)

- **The passing game is the problem, not the run game.** Tennessee's pass offense ranks 23rd of 32 in EPA per play (−0.05, league +0.04) and 21st in success rate, while its runs rank 6th in success rate (47.3% vs. 42.6% league). The run game is staying on schedule; the passing game isn't finishing drives.
- **They run far more than the league on 2nd & long, which sets up 3rd & long.** The Titans pass 56% of the time on 2nd & 7+ (league: 72%, 63 plays). Then on 3rd & 7+ they pass about 93%, so defenses know what's coming. Passing a little more on 2nd & long, or mixing in a high-percentage throw, could keep 3rd downs manageable.
- **Red-zone play-calling matches the league, but the results don't.** Their red-zone pass rate (53%) is almost identical to the league's (54%), yet they average −0.08 EPA per play there against +0.05 league-wide (100 plays). That points to execution rather than tendencies, and is worth a film study of the red-zone passing concepts.

Treat all three as leads to check on film: with ~11 games, none is proof.

Defensive note: through Week 12 the Titans' defense ranks 31st of 32 against the pass in EPA allowed (+0.23 per play, league +0.04) and allows +0.18 EPA per play in the red zone (league +0.05), so the defense's pass coverage is as big a story as the offense's passing game.
