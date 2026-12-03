-- 11_def_fourth_down.sql
-- DEFENSE: on 4th down, how often do opponents go for it against this defense, and how often do they convert?
-- Reads raw `pbp` (not the `plays` view) so punts and field goals count as "opponent chose not to go".

WITH fourth AS (
    SELECT
        defteam,
        CASE WHEN ydstogo <= 3 THEN 'short (1-3)'
             WHEN ydstogo <= 6 THEN 'medium (4-6)'
             ELSE 'long (7+)' END AS distance,
        (play_type IN ('pass', 'run'))::INT AS went_for_it,
        -- fourth_down_converted is 1 only on a go-for-it that got the first down
        coalesce(fourth_down_converted, 0)  AS converted
    FROM pbp
    WHERE season_type = 'REG'
      AND down = 4
      AND play_type IN ('pass', 'run', 'punt', 'field_goal')
      AND qb_kneel = 0 AND qb_spike = 0
      AND defteam IS NOT NULL
)
SELECT defteam AS team, distance,
       count(*)                   AS snaps,
       sum(went_for_it)           AS went_for_it,
       round(avg(went_for_it), 3) AS go_rate_faced,
       sum(converted)             AS converted,
       -- Conversion rate allowed = conversions / go-for-it attempts (NULL if no attempts: avoids divide-by-zero)
       round(sum(converted) * 1.0 / nullif(sum(went_for_it), 0), 3) AS conv_rate_allowed
FROM fourth
GROUP BY defteam, distance
UNION ALL
SELECT 'LEAGUE', distance, count(*), sum(went_for_it), round(avg(went_for_it), 3),
       sum(converted), round(sum(converted) * 1.0 / nullif(sum(went_for_it), 0), 3)
FROM fourth
GROUP BY distance
ORDER BY team, distance;
