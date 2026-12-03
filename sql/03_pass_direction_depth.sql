-- 03_pass_direction_depth.sql
-- Where does each team throw (short/deep x left/middle/right) and run (left/middle/right)?
-- Shows share of attempts and EPA per attempt. All situations (not just neutral).
-- Needs the `plays` view from 01_clean_plays.sql.

WITH tagged AS (
    -- Passes that have a recorded depth and location (this drops sacks and throwaways with no target info)
    SELECT posteam, 'pass' AS kind, pass_length AS depth, pass_location AS direction, epa
    FROM plays
    WHERE play_type = 'pass' AND pass_length IS NOT NULL AND pass_location IS NOT NULL
    UNION ALL
    -- Designed runs only: is_dropback = 0 removes QB scrambles
    SELECT posteam, 'run' AS kind, NULL AS depth, run_location AS direction, epa
    FROM plays
    WHERE play_type = 'run' AND is_dropback = 0 AND run_location IS NOT NULL
),
by_team AS (
    SELECT posteam AS team, kind, depth, direction,
           count(*)             AS attempts,
           round(avg(epa), 3)   AS epa_per_play
    FROM tagged
    GROUP BY posteam, kind, depth, direction
),
league AS (
    SELECT 'LEAGUE' AS team, kind, depth, direction,
           count(*) AS attempts,
           round(avg(epa), 3) AS epa_per_play
    FROM tagged
    GROUP BY kind, depth, direction
)
SELECT *,
       -- Share = this cell's attempts / all attempts of the same kind (pass or run) for that team.
       -- The window function sum(...) OVER (PARTITION BY ...) gives the total without collapsing rows.
       round(attempts * 1.0 / sum(attempts) OVER (PARTITION BY team, kind), 3) AS share
FROM (SELECT * FROM by_team UNION ALL SELECT * FROM league)
ORDER BY team, kind, depth, direction;
