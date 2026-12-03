-- 14_offense_position_groups.sql
-- Position-GROUP stats per team (e.g. "the Titans' WR room": every WR target, all players combined),
-- with each team's percentile and rank (1 = best of 32) at that position, plus a LEAGUE row.
-- The formulas match 13_offense_players.sql; only the GROUP BY changes (team instead of team + player).
-- Long output: one row per team per position per stat.
-- Needs the `skill_plays` view from 01_clean_plays.sql.

WITH metrics(position, metric, label, direction) AS (
    -- Same list as 13 (1 = higher is better, -1 = lower is better, 0 = style, not judged)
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
tagged AS (
    -- Every skill_plays row, plus a "grp" column: the team code, or 'LEAGUE' for a second copy.
    -- Stacking a LEAGUE copy lets ONE set of formulas produce both the team rows and the league average.
    SELECT posteam AS grp, * FROM skill_plays
    UNION ALL
    SELECT 'LEAGUE' AS grp, * FROM skill_plays
),
team_targets AS (
    SELECT grp, count(*) AS team_targets FROM tagged WHERE role = 'target' GROUP BY grp
),
qb AS (
    SELECT grp AS team, 'QB' AS position,
           count(*) AS volume, 'dropbacks' AS volume_label,
           avg(epa) AS epa_per_play, avg(success) AS success_rate,
           avg(cpoe) / 100 AS cpoe, avg(sack) AS sack_rate,
           sum(interception) / sum(complete_pass + incomplete_pass + interception) AS int_rate,
           avg(air_yards) AS adot
    FROM tagged WHERE role = 'dropback' AND position = 'QB'
    GROUP BY grp
),
rb AS (
    SELECT grp AS team, 'RB' AS position,
           count(*) AS volume, 'carries' AS volume_label,
           avg(epa) AS epa_per_play, avg(success) AS success_rate,
           avg(yards_gained) AS yards_per_carry,
           avg(CASE WHEN yards_gained >= 10 THEN 1 ELSE 0 END) AS explosive_rate,
           avg(CASE WHEN yards_gained <= 0  THEN 1 ELSE 0 END) AS stuff_rate
    FROM tagged WHERE role = 'carry' AND position = 'RB'
    GROUP BY grp
),
rec AS (
    SELECT s.grp AS team, s.position,
           count(*) AS volume, 'targets' AS volume_label,
           avg(s.epa) AS epa_per_play, avg(s.complete_pass) AS catch_rate,
           avg(s.yards_gained) AS yards_per_target,
           sum(s.yards_after_catch) / nullif(sum(s.complete_pass), 0) AS yac_per_rec,
           count(*) / any_value(t.team_targets) AS target_share,
           avg(s.air_yards) AS adot
    FROM tagged s JOIN team_targets t ON t.grp = s.grp
    WHERE s.role = 'target' AND s.position IN ('WR', 'TE')
    GROUP BY s.grp, s.position
),
long AS (
    UNPIVOT (SELECT * FROM qb UNION ALL BY NAME SELECT * FROM rb UNION ALL BY NAME SELECT * FROM rec)
    ON epa_per_play, success_rate, cpoe, sack_rate, int_rate, adot,
       yards_per_carry, explosive_rate, stuff_rate,
       catch_rate, yards_per_target, yac_per_rec, target_share
    INTO NAME metric VALUE value
),
scored AS (
    SELECT l.*, m.label, m.direction,
           -- "Goodness" score: flip lower-is-better stats so a higher score is always better
           CASE WHEN m.direction = -1 THEN -l.value ELSE l.value END AS score
    FROM long l
    JOIN metrics m ON m.position = l.position AND m.metric = l.metric
)
SELECT team, position, volume, volume_label, metric, label, direction,
       round(value, 3) AS value,
       -- Rank and percentile among the 32 teams only (the LEAGUE row gets NULL)
       CASE WHEN team <> 'LEAGUE' THEN
           rank() OVER (PARTITION BY position, metric, team = 'LEAGUE' ORDER BY score DESC) END AS rank,
       CASE WHEN team <> 'LEAGUE' THEN
           round(100 * percent_rank() OVER (PARTITION BY position, metric, team = 'LEAGUE' ORDER BY score)) END AS pct
FROM scored
ORDER BY team, position, metric;
