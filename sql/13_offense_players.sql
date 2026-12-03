-- 13_offense_players.sql
-- Player-level stats for QBs, RBs, WRs and TEs, with each player's PERCENTILE among
-- qualified players at his position (100 = best in the league, 0 = worst).
-- Output is "long": one row per player per stat, which keeps the percentile math in one place
-- and is the shape Tableau prefers.
-- Needs the `skill_plays` view from 01_clean_plays.sql (which needs the `rosters` table).

WITH thresholds(position, min_volume, show_min, volume_label) AS (
    -- min_volume: playing time needed to get a percentile (~11 games played so far).
    -- show_min:   below this, the player isn't listed at all (one-off trick plays etc.).
    VALUES ('QB', 100, 10, 'dropbacks'),
           ('RB',  60, 10, 'carries'),
           ('WR',  30,  5, 'targets'),
           ('TE',  20,  5, 'targets')
),
metrics(position, metric, label, direction) AS (
    -- direction:  1 = higher is better,  -1 = lower is better,
    --             0 = style, not quality (e.g. deep vs. short passer): shown but not judged.
    VALUES ('QB', 'epa_per_play',     'EPA per dropback',          1),
           ('QB', 'success_rate',     'Success rate',              1),
           ('QB', 'cpoe',             'Completion % over expected', 1),
           ('QB', 'sack_rate',        'Sack rate',                -1),
           ('QB', 'int_rate',         'Interception rate',        -1),
           ('QB', 'adot',             'Avg. depth of throw',       0),
           ('RB', 'epa_per_play',     'EPA per carry',             1),
           ('RB', 'success_rate',     'Success rate',              1),
           ('RB', 'yards_per_carry',  'Yards per carry',           1),
           ('RB', 'explosive_rate',   'Explosive runs (10+ yds)',  1),
           ('RB', 'stuff_rate',       'Stuffed (0 or fewer yds)', -1),
           ('WR', 'epa_per_play',     'EPA per target',            1),
           ('WR', 'catch_rate',       'Catch rate',                1),
           ('WR', 'yards_per_target', 'Yards per target',          1),
           ('WR', 'yac_per_rec',      'Yards after catch per catch', 1),
           ('WR', 'target_share',     'Share of team targets',     0),
           ('WR', 'adot',             'Avg. depth of target',      0),
           ('TE', 'epa_per_play',     'EPA per target',            1),
           ('TE', 'catch_rate',       'Catch rate',                1),
           ('TE', 'yards_per_target', 'Yards per target',          1),
           ('TE', 'yac_per_rec',      'Yards after catch per catch', 1),
           ('TE', 'target_share',     'Share of team targets',     0),
           ('TE', 'adot',             'Avg. depth of target',      0)
),
now AS (
    -- Each player's CURRENT team and roster status (latest roster entry). If current_team differs
    -- from `team`, he has left (traded or signed elsewhere); the dashboard marks those rows.
    SELECT gsis_id, team AS current_team, status AS roster_status
    FROM rosters WHERE gsis_id IS NOT NULL
    QUALIFY row_number() OVER (PARTITION BY gsis_id ORDER BY week DESC NULLS LAST) = 1
),
team_targets AS (
    -- All targets per team (RBs included), the denominator for target share
    SELECT posteam AS team, count(*) AS team_targets
    FROM skill_plays WHERE role = 'target'
    GROUP BY posteam
),
qb AS (
    -- QBs: every dropback. A throw = complete, incomplete or intercepted (sacks and scrambles aren't throws).
    SELECT posteam AS team, 'QB' AS position, player_id, any_value(player_name) AS player,
           count(*)                                AS volume,
           avg(epa)                                AS epa_per_play,
           avg(success)                            AS success_rate,
           avg(cpoe) / 100                         AS cpoe,        -- nflverse stores it in points; /100 to match the other rates
           avg(sack)                               AS sack_rate,
           sum(interception) / sum(complete_pass + incomplete_pass + interception) AS int_rate,
           avg(air_yards)                          AS adot         -- avg() skips NULLs, so sacks/scrambles don't count
    FROM skill_plays
    WHERE role = 'dropback' AND position = 'QB'
    GROUP BY posteam, player_id
),
rb AS (
    -- RBs: designed runs only
    SELECT posteam AS team, 'RB' AS position, player_id, any_value(player_name) AS player,
           count(*)                                AS volume,
           avg(epa)                                AS epa_per_play,
           avg(success)                            AS success_rate,
           avg(yards_gained)                       AS yards_per_carry,
           avg(CASE WHEN yards_gained >= 10 THEN 1 ELSE 0 END) AS explosive_rate,
           avg(CASE WHEN yards_gained <= 0  THEN 1 ELSE 0 END) AS stuff_rate
    FROM skill_plays
    WHERE role = 'carry' AND position = 'RB'
    GROUP BY posteam, player_id
),
rec AS (
    -- WRs and TEs: every target
    SELECT s.posteam AS team, s.position, s.player_id, any_value(s.player_name) AS player,
           count(*)                                AS volume,
           avg(s.epa)                              AS epa_per_play,
           avg(s.complete_pass)                    AS catch_rate,
           avg(s.yards_gained)                     AS yards_per_target,
           sum(s.yards_after_catch) / nullif(sum(s.complete_pass), 0) AS yac_per_rec,
           count(*) / any_value(t.team_targets)    AS target_share,
           avg(s.air_yards)                        AS adot
    FROM skill_plays s
    JOIN team_targets t ON t.team = s.posteam
    WHERE s.role = 'target' AND s.position IN ('WR', 'TE')
    GROUP BY s.posteam, s.position, s.player_id
),
wide AS (
    -- Stack the three groups. UNION ALL BY NAME lines columns up by name and fills the gaps with NULL.
    SELECT * FROM qb UNION ALL BY NAME SELECT * FROM rb UNION ALL BY NAME SELECT * FROM rec
),
long AS (
    -- UNPIVOT: one row per player per stat. NULL stats (e.g. a QB has no catch_rate) are dropped.
    UNPIVOT wide
    ON epa_per_play, success_rate, cpoe, sack_rate, int_rate, adot,
       yards_per_carry, explosive_rate, stuff_rate,
       catch_rate, yards_per_target, yac_per_rec, target_share
    INTO NAME metric VALUE value
),
scored AS (
    SELECT l.team, l.position, l.player_id, l.player, l.volume, q.volume_label,
           l.volume >= q.min_volume AS qualified,
           l.metric, m.label, m.direction, l.value
    FROM long l
    JOIN metrics    m ON m.position = l.position AND m.metric = l.metric   -- keeps only the stats listed above
    JOIN thresholds q ON q.position = l.position
    WHERE l.volume >= q.show_min
)
SELECT team, position, player_id, player, now.current_team, now.roster_status,
       volume, volume_label, qualified,
       metric, label, direction,
       round(value, 3) AS value,
       -- Percentile among QUALIFIED players at the same position, for the same stat.
       -- For "lower is better" stats we rank on -value, so the best player still gets 100.
       CASE WHEN qualified THEN
           round(100 * percent_rank() OVER (
               PARTITION BY position, metric, qualified
               ORDER BY CASE WHEN direction = -1 THEN -value ELSE value END))
       END AS pct
FROM scored
LEFT JOIN now ON now.gsis_id = scored.player_id
ORDER BY team, position, volume DESC, player, metric;
