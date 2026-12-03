-- 08_def_down_distance.sql
-- DEFENSE: how often do opponents pass against each defense, by down and distance?
-- Same idea as 02, but grouped by defteam (the defense) instead of posteam (the offense).
-- Neutral situations only. Needs the `plays` view from 01_clean_plays.sql.

WITH base AS (
    SELECT
        defteam,
        down,
        -- Same buckets as 02: 1st down splits into "10" (exactly 1st & 10) and "other";
        -- 2nd and 3rd down use short / medium / long. CASE stops at the first WHEN that matches.
        CASE WHEN down = 1 AND ydstogo = 10 THEN '10'
             WHEN down = 1                  THEN 'other'
             WHEN ydstogo <= 3 THEN 'short (1-3)'
             WHEN ydstogo <= 6 THEN 'medium (4-6)'
             ELSE 'long (7+)' END AS distance,
        is_dropback
    FROM plays
    WHERE is_neutral
      AND down BETWEEN 1 AND 3
      AND defteam IS NOT NULL
),
by_team AS (
    SELECT defteam AS team, down, distance,
           count(*)                   AS plays,
           round(avg(is_dropback), 3) AS pass_rate_faced   -- share of snaps where the offense dropped back
    FROM base
    GROUP BY defteam, down, distance
),
league AS (
    SELECT 'LEAGUE' AS team, down, distance,
           count(*) AS plays,
           round(avg(is_dropback), 3) AS pass_rate_faced
    FROM base
    GROUP BY down, distance
)
SELECT * FROM by_team
UNION ALL
SELECT * FROM league
ORDER BY team, down, distance;
