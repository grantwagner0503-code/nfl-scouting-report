-- 09_def_pass_run_direction.sql
-- DEFENSE: where do opponents throw and run against each defense, and how well does it work for them?
-- epa_per_play is EPA ALLOWED: lower (more negative) is better for the defense.
-- All situations. Needs the `plays` view from 01_clean_plays.sql.

WITH tagged AS (
    -- Passes with a recorded depth and location
    SELECT defteam, 'pass' AS kind, pass_length AS depth, pass_location AS direction, epa
    FROM plays
    WHERE play_type = 'pass' AND pass_length IS NOT NULL AND pass_location IS NOT NULL
    UNION ALL
    -- Designed runs only (is_dropback = 0 removes QB scrambles)
    SELECT defteam, 'run' AS kind, NULL AS depth, run_location AS direction, epa
    FROM plays
    WHERE play_type = 'run' AND is_dropback = 0 AND run_location IS NOT NULL
),
by_team AS (
    SELECT defteam AS team, kind, depth, direction,
           count(*)           AS attempts,
           round(avg(epa), 3) AS epa_per_play
    FROM tagged
    WHERE defteam IS NOT NULL
    GROUP BY defteam, kind, depth, direction
),
league AS (
    SELECT 'LEAGUE' AS team, kind, depth, direction,
           count(*) AS attempts,
           round(avg(epa), 3) AS epa_per_play
    FROM tagged
    GROUP BY kind, depth, direction
)
SELECT *,
       -- Share of the opponent's passes (or runs) that went to this zone
       round(attempts * 1.0 / sum(attempts) OVER (PARTITION BY team, kind), 3) AS share
FROM (SELECT * FROM by_team UNION ALL SELECT * FROM league)
ORDER BY team, kind, depth, direction;
