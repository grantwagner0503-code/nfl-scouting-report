-- 05_fourth_down.sql
-- Go-for-it rate on 4th down by distance bucket.
-- This reads the raw `pbp` table (not the `plays` view), because the view removes
-- punts and field goals, and we need those to know how often a team chose NOT to go.

WITH fourth AS (
    SELECT
        posteam,
        CASE WHEN ydstogo <= 3 THEN 'short (1-3)'
             WHEN ydstogo <= 6 THEN 'medium (4-6)'
             ELSE 'long (7+)' END AS distance,
        -- 1 if the offense kept the offense on the field (a run or pass attempt)
        (play_type IN ('pass', 'run'))::INT AS went_for_it
    FROM pbp
    WHERE season_type = 'REG'
      AND down = 4
      AND play_type IN ('pass', 'run', 'punt', 'field_goal')   -- the four real 4th-down choices
      AND qb_kneel = 0 AND qb_spike = 0
      AND posteam IS NOT NULL
)
SELECT posteam AS team, distance,
       count(*)                     AS snaps,
       sum(went_for_it)             AS went_for_it,
       round(avg(went_for_it), 3)   AS go_rate
FROM fourth
GROUP BY posteam, distance
UNION ALL
SELECT 'LEAGUE', distance, count(*), sum(went_for_it), round(avg(went_for_it), 3)
FROM fourth
GROUP BY distance
ORDER BY team, distance;
