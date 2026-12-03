-- 12_def_efficiency_vs_league.sql
-- DEFENSE: EPA and success rate ALLOWED against passes, runs and overall, plus sack and takeaway rates.
-- Ranks run 1-32 where 1 = best defense (lowest EPA/success allowed; highest sack/takeaway rate).
-- "Pass" = dropbacks (includes sacks and scrambles); "run" = designed runs.
-- All situations. Needs the `plays` view from 01_clean_plays.sql.

WITH tagged AS (
    SELECT defteam, epa, success, sack, interception, fumble_lost,
           CASE WHEN is_dropback = 1 THEN 'pass' ELSE 'run' END AS split
    FROM plays WHERE defteam IS NOT NULL
    UNION ALL
    -- Second copy of every play labelled 'overall' so one GROUP BY gives all three splits
    SELECT defteam, epa, success, sack, interception, fumble_lost, 'overall' FROM plays WHERE defteam IS NOT NULL
),
team_stats AS (
    SELECT defteam AS team, split,
           count(*)                                             AS plays,
           round(avg(epa), 3)                                   AS epa_allowed,
           round(avg(success), 3)                               AS success_allowed,
           round(sum(sack) * 1.0 / count(*), 3)                 AS sack_rate,       -- sacks per play in this split
           round(sum(interception + fumble_lost) * 1.0 / count(*), 3) AS takeaway_rate  -- INT + fumbles lost per play
    FROM tagged
    GROUP BY defteam, split
),
ranked AS (
    SELECT *,
           rank() OVER (PARTITION BY split ORDER BY epa_allowed ASC)      AS epa_rank,       -- lowest allowed = 1
           rank() OVER (PARTITION BY split ORDER BY success_allowed ASC)  AS success_rank,
           rank() OVER (PARTITION BY split ORDER BY sack_rate DESC)       AS sack_rank,      -- most sacks = 1
           rank() OVER (PARTITION BY split ORDER BY takeaway_rate DESC)   AS takeaway_rank
    FROM team_stats
),
league AS (
    SELECT 'LEAGUE' AS team, split,
           count(*) AS plays,
           round(avg(epa), 3) AS epa_allowed,
           round(avg(success), 3) AS success_allowed,
           round(sum(sack) * 1.0 / count(*), 3) AS sack_rate,
           round(sum(interception + fumble_lost) * 1.0 / count(*), 3) AS takeaway_rate,
           NULL::INT AS epa_rank, NULL::INT AS success_rank, NULL::INT AS sack_rank, NULL::INT AS takeaway_rank
    FROM tagged
    GROUP BY split
)
SELECT * FROM ranked
UNION ALL
SELECT * FROM league
ORDER BY team, split;
