-- 10_def_red_zone.sql
-- DEFENSE: red-zone results allowed (opponent's offense inside the 20 against this defense).
-- Lower EPA and lower success rate allowed = better defense.
-- All situations. Needs the `plays` view from 01_clean_plays.sql.

WITH rz AS (
    SELECT defteam, is_dropback, epa, success
    FROM plays
    WHERE yardline_100 <= 20 AND defteam IS NOT NULL
)
SELECT defteam AS team,
       count(*)                   AS plays,
       round(avg(is_dropback), 3) AS pass_rate_faced,
       round(avg(epa), 3)         AS epa_allowed,
       round(avg(success), 3)     AS success_allowed
FROM rz
GROUP BY defteam
UNION ALL
SELECT 'LEAGUE', count(*), round(avg(is_dropback), 3), round(avg(epa), 3), round(avg(success), 3)
FROM rz
ORDER BY team;
