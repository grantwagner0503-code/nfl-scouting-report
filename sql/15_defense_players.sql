-- 15_defense_players.sql
-- Player-level stats for defenders (DL, EDGE, LB, CB, S), with each player's PERCENTILE among
-- qualified players in his position group (100 = best, 0 = worst).
-- "Allowed" stats are lower-is-better, so they're ranked on -value: the stingiest player still gets 100.
-- Long output (one row per player per stat), like 13_offense_players.sql.
-- Needs the `def_players` view from 01_clean_plays.sql.

WITH metrics(position, metric, label, direction) AS (
    -- direction: 1 = higher is better, -1 = lower is better, 0 = style (scheme/role), shown but not judged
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
rates AS (
    SELECT team, position, player_id, player, detail_position, current_team, roster_status,
           snaps AS volume,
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
           -- NFL passer rating, computed once from the season totals (averaging weekly ratings would
           -- give a 2-target game the same weight as a 12-target game). Each part is capped at 0..2.375.
           CASE WHEN targets > 0 THEN 100.0 / 6 * (
                 greatest(0, least(2.375, (completions_allowed / targets - 0.3) * 5))
               + greatest(0, least(2.375, (yards_allowed / targets - 3) * 0.25))
               + greatest(0, least(2.375, tds_allowed / targets * 20))
               + greatest(0, least(2.375, 2.375 - ints / targets * 25)))
           END AS passer_rating_allowed
    FROM def_players
    WHERE position IS NOT NULL
),
long AS (
    UNPIVOT rates
    ON pressures_p100, sacks_p100, qb_hits_p100, tfl_p100, tackles_p100, targets_p100,
       missed_tackle_pct, completion_pct_allowed, yards_per_target_allowed, pd_per_target, passer_rating_allowed
    INTO NAME metric VALUE value
),
scored AS (
    SELECT l.*, m.label, m.direction,
           'snaps' AS volume_label,
           l.volume >= 250 AS qualified     -- ~1/3 of a team's defensive snaps so far
    FROM long l
    JOIN metrics m ON m.position = l.position AND m.metric = l.metric
    WHERE l.volume >= 50                     -- below this the player isn't listed
)
SELECT team, position, detail_position, player_id, player, current_team, roster_status,
       volume, volume_label, qualified,
       metric, label, direction,
       round(value, 3) AS value,
       CASE WHEN qualified THEN
           round(100 * percent_rank() OVER (
               PARTITION BY position, metric, qualified
               ORDER BY CASE WHEN direction = -1 THEN -value ELSE value END))
       END AS pct
FROM scored
ORDER BY team, position, volume DESC, player, metric;
