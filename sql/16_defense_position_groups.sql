-- 16_defense_position_groups.sql
-- Position-GROUP stats per team for the defense (e.g. "the Titans' CB room": all corners combined),
-- with each team's rank (1 = best of 32) and percentile at that position, plus a LEAGUE row.
-- Counting stats are SUMMED across the group first, then turned into rates, so a player who
-- played 600 snaps counts more than one who played 60.
-- Needs the `def_players` view from 01_clean_plays.sql.

WITH metrics(position, metric, label, direction) AS (
    -- Same list as 15 (1 = higher is better, -1 = lower is better, 0 = style, not judged)
    VALUES ('DL',   'pressures_p100',  'Pressures per 100 snaps',       1),
           ('DL',   'sacks_p100',      'Sacks per 100 snaps',           1),
           ('DL',   'qb_hits_p100',    'QB hits per 100 snaps',         1),
           ('DL',   'tfl_p100',        'Tackles for loss per 100 snaps', 1),
           ('DL',   'missed_tackle_pct', 'Missed tackle %',            -1),
           ('EDGE', 'pressures_p100',  'Pressures per 100 snaps',       1),
           ('EDGE', 'sacks_p100',      'Sacks per 100 snaps',           1),
           ('EDGE', 'qb_hits_p100',    'QB hits per 100 snaps',         1),
           ('EDGE', 'tfl_p100',        'Tackles for loss per 100 snaps', 1),
           ('EDGE', 'missed_tackle_pct', 'Missed tackle %',            -1),
           ('LB',   'tackles_p100',    'Tackles per 100 snaps',         0),
           ('LB',   'tfl_p100',        'Tackles for loss per 100 snaps', 1),
           ('LB',   'missed_tackle_pct', 'Missed tackle %',            -1),
           ('LB',   'pressures_p100',  'Pressures per 100 snaps',       0),
           ('LB',   'yards_per_target_allowed', 'Yards per target allowed', -1),
           ('LB',   'passer_rating_allowed',    'Passer rating allowed',    -1),
           ('CB',   'targets_p100',    'Targets per 100 snaps',         0),
           ('CB',   'completion_pct_allowed',   'Completion % allowed',     -1),
           ('CB',   'yards_per_target_allowed', 'Yards per target allowed', -1),
           ('CB',   'passer_rating_allowed',    'Passer rating allowed',    -1),
           ('CB',   'pd_per_target',   'Passes defended per target',    1),
           ('CB',   'missed_tackle_pct', 'Missed tackle %',            -1),
           ('S',    'targets_p100',    'Targets per 100 snaps',         0),
           ('S',    'completion_pct_allowed',   'Completion % allowed',     -1),
           ('S',    'yards_per_target_allowed', 'Yards per target allowed', -1),
           ('S',    'passer_rating_allowed',    'Passer rating allowed',    -1),
           ('S',    'pd_per_target',   'Passes defended per target',    1),
           ('S',    'missed_tackle_pct', 'Missed tackle %',            -1)
),
totals AS (
    -- Each team's group totals, plus a 'LEAGUE' copy of every player for the league-wide totals
    SELECT grp AS team, position,
           sum(snaps) AS snaps, sum(pressures) AS pressures, sum(sacks) AS sacks, sum(qb_hits) AS qb_hits,
           sum(tfl) AS tfl, sum(tackles) AS tackles, sum(missed_tackles) AS missed_tackles,
           sum(targets) AS targets, sum(completions_allowed) AS completions_allowed,
           sum(yards_allowed) AS yards_allowed, sum(tds_allowed) AS tds_allowed, sum(ints) AS ints,
           sum(passes_defended) AS passes_defended
    FROM (SELECT team AS grp, * FROM def_players UNION ALL SELECT 'LEAGUE' AS grp, * FROM def_players)
    WHERE position IS NOT NULL
    GROUP BY grp, position
),
rates AS (
    -- Same formulas as 15, applied to the group totals
    SELECT team, position, snaps AS volume,
           100.0 * pressures / snaps          AS pressures_p100,
           100.0 * sacks / snaps              AS sacks_p100,
           100.0 * qb_hits / snaps            AS qb_hits_p100,
           100.0 * tfl / snaps                AS tfl_p100,
           100.0 * tackles / snaps            AS tackles_p100,
           100.0 * targets / snaps            AS targets_p100,
           missed_tackles / nullif(tackles + missed_tackles, 0) AS missed_tackle_pct,
           completions_allowed / nullif(targets, 0)             AS completion_pct_allowed,
           yards_allowed / nullif(targets, 0)                   AS yards_per_target_allowed,
           passes_defended / nullif(targets, 0)                 AS pd_per_target,
           CASE WHEN targets > 0 THEN 100.0 / 6 * (
                 greatest(0, least(2.375, (completions_allowed / targets - 0.3) * 5))
               + greatest(0, least(2.375, (yards_allowed / targets - 3) * 0.25))
               + greatest(0, least(2.375, tds_allowed / targets * 20))
               + greatest(0, least(2.375, 2.375 - ints / targets * 25)))
           END AS passer_rating_allowed
    FROM totals
),
long AS (
    UNPIVOT rates
    ON pressures_p100, sacks_p100, qb_hits_p100, tfl_p100, tackles_p100, targets_p100,
       missed_tackle_pct, completion_pct_allowed, yards_per_target_allowed, pd_per_target, passer_rating_allowed
    INTO NAME metric VALUE value
),
scored AS (
    SELECT l.*, m.label, m.direction, 'snaps' AS volume_label,
           CASE WHEN m.direction = -1 THEN -l.value ELSE l.value END AS score   -- higher score = better
    FROM long l
    JOIN metrics m ON m.position = l.position AND m.metric = l.metric
)
SELECT team, position, volume, volume_label, metric, label, direction,
       round(value, 3) AS value,
       CASE WHEN team <> 'LEAGUE' THEN
           rank() OVER (PARTITION BY position, metric, team = 'LEAGUE' ORDER BY score DESC) END AS rank,
       CASE WHEN team <> 'LEAGUE' THEN
           round(100 * percent_rank() OVER (PARTITION BY position, metric, team = 'LEAGUE' ORDER BY score)) END AS pct
FROM scored
ORDER BY team, position, metric;
