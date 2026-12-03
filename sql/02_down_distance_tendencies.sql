-- 02_down_distance_tendencies.sql
-- Pass rate by down (1-3) and distance bucket, for each team and the league.
-- Needs the `plays` view from 01_clean_plays.sql. Neutral situations only.

WITH base AS (
    SELECT
        posteam,
        down,
        -- Bucket "yards to go". CASE checks its WHEN lines top to bottom and stops at the first match.
        -- 1st down gets its own two buckets: ~89% of neutral 1st downs are exactly 1st & 10,
        -- so short/medium/long would leave tiny, noisy samples (often 0-3 plays per team).
        -- "other" = goal-to-go near the end zone, or 1st & 15/20 after a penalty.
        CASE WHEN down = 1 AND ydstogo = 10 THEN '10'
             WHEN down = 1                  THEN 'other'
             -- 2nd and 3rd down: short / medium / long (hundreds of plays per bucket league-wide)
             WHEN ydstogo <= 3 THEN 'short (1-3)'
             WHEN ydstogo <= 6 THEN 'medium (4-6)'
             ELSE 'long (7+)' END AS distance,
        is_dropback
    FROM plays
    WHERE is_neutral              -- ignore garbage time and end-of-half plays
      AND down BETWEEN 1 AND 3    -- 4th down gets its own file (05)
),
by_team AS (
    SELECT posteam AS team, down, distance,
           count(*)                        AS plays,
           round(avg(is_dropback), 3)      AS pass_rate   -- avg of 0/1 flag = share of dropbacks
    FROM base
    GROUP BY posteam, down, distance
),
league AS (
    -- Same calculation with no team split = league average
    SELECT 'LEAGUE' AS team, down, distance,
           count(*) AS plays,
           round(avg(is_dropback), 3) AS pass_rate
    FROM base
    GROUP BY down, distance
)
SELECT * FROM by_team
UNION ALL
SELECT * FROM league
ORDER BY team, down, distance;
