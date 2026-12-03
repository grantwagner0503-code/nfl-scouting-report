-- 06_efficiency_vs_league.sql
-- EPA per play and success rate for passes and runs, plus each team's league rank (1 = best of 32).
-- All situations. "Pass" = dropbacks (includes sacks/scrambles); "run" = designed runs.
-- Needs the `plays` view from 01_clean_plays.sql.

WITH team_stats AS (
    SELECT posteam AS team,
           CASE WHEN is_dropback = 1 THEN 'pass' ELSE 'run' END AS split,
           count(*)                AS plays,
           round(avg(epa), 3)      AS epa_per_play,
           round(avg(success), 3)  AS success_rate
    FROM plays
    GROUP BY 1, 2
),
ranked AS (
    -- RANK() OVER (PARTITION BY split ...) ranks all 32 teams separately for passing and running
    SELECT *,
           rank() OVER (PARTITION BY split ORDER BY epa_per_play DESC)  AS epa_rank,
           rank() OVER (PARTITION BY split ORDER BY success_rate DESC)  AS success_rank
    FROM team_stats
),
league AS (
    SELECT 'LEAGUE' AS team,
           CASE WHEN is_dropback = 1 THEN 'pass' ELSE 'run' END AS split,
           count(*) AS plays,
           round(avg(epa), 3) AS epa_per_play,
           round(avg(success), 3) AS success_rate,
           NULL::INT AS epa_rank, NULL::INT AS success_rank
    FROM plays
    GROUP BY 2
)
SELECT * FROM ranked
UNION ALL
SELECT * FROM league
ORDER BY team, split;
