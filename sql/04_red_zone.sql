-- 04_red_zone.sql
-- Red zone (opponent's 20-yard line and in): pass rate, EPA per play, success rate.
-- All situations, since red-zone play-calling is shaped by field position, not win probability.
-- Needs the `plays` view from 01_clean_plays.sql.

WITH rz AS (
    SELECT posteam, is_dropback, epa, success
    FROM plays
    WHERE yardline_100 <= 20
)
SELECT posteam AS team,
       count(*)                    AS plays,
       round(avg(is_dropback), 3)  AS pass_rate,
       round(avg(epa), 3)          AS epa_per_play,
       round(avg(success), 3)      AS success_rate
FROM rz
GROUP BY posteam
UNION ALL
SELECT 'LEAGUE', count(*), round(avg(is_dropback), 3), round(avg(epa), 3), round(avg(success), 3)
FROM rz
ORDER BY team;
