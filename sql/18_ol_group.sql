-- 18_ol_group.sql
-- The offensive line as a UNIT, per team, with rank (1 = best of 32) and percentile, plus a LEAGUE row.
-- These are results the line drives but doesn't control alone: a QB who holds the ball draws pressure,
-- a patient RB changes yards before contact. Read them as "how this offense's protection and run
-- blocking turned out", not as a pure line grade.
-- Same output columns as 14_offense_position_groups.sql.
-- Needs the `plays` and `ol_players` views (01) and the pfr_pass / pfr_rush tables.

WITH metrics(metric, label, direction) AS (
    VALUES ('pressure_rate_allowed', 'QB pressure rate allowed',       -1),
           ('sack_rate_allowed',     'Sack rate allowed',              -1),
           ('ybc_per_carry',         'Yards before contact per carry',  1),
           ('stuff_rate',            'Runs stuffed (0 or fewer yds)',  -1),
           ('penalties_p100',        'OL penalties per 100 snaps',     -1),
           ('top5_snap_share',       'Starting-five snap share',        0)   -- continuity: style, not judged
),
passing AS (
    -- Dropbacks and sacks from play-by-play (same definition as the rest of the dashboard)
    SELECT posteam AS team, count(*) AS dropbacks, sum(sack) AS sacks
    FROM plays WHERE is_dropback = 1 GROUP BY posteam
),
running AS (
    -- Designed runs (scrambles excluded)
    SELECT posteam AS team, count(*) AS runs, sum(CASE WHEN yards_gained <= 0 THEN 1 ELSE 0 END) AS stuffs
    FROM plays WHERE is_dropback = 0 GROUP BY posteam
),
pressure AS (
    -- PFR charts how often each QB was pressured; add up every QB the team used
    SELECT team, sum(times_pressured) AS pressured
    FROM pfr_pass WHERE game_type = 'REG' GROUP BY team
),
contact AS (
    -- PFR: yards the ball carrier gained before a defender first touched him
    SELECT team, sum(rushing_yards_before_contact) AS ybc, sum(carries) AS carries
    FROM pfr_rush WHERE game_type = 'REG' GROUP BY team
),
line AS (
    -- Line totals, plus the snaps of the team's 5 most-used linemen (continuity)
    SELECT team, sum(snaps) AS ol_snaps, sum(penalties) AS ol_penalties,
           sum(snaps) FILTER (WHERE snap_rank <= 5) AS top5_snaps
    FROM (SELECT *, row_number() OVER (PARTITION BY team ORDER BY snaps DESC) AS snap_rank FROM ol_players)
    GROUP BY team
),
teams AS (
    SELECT * FROM passing
    JOIN running  USING (team)
    JOIN pressure USING (team)
    JOIN contact  USING (team)
    JOIN line     USING (team)
),
totals AS (
    -- Each team, plus a LEAGUE row that adds every team's counts together
    SELECT * FROM teams
    UNION ALL
    SELECT 'LEAGUE', sum(dropbacks), sum(sacks), sum(runs), sum(stuffs), sum(pressured),
           sum(ybc), sum(carries), sum(ol_snaps), sum(ol_penalties), sum(top5_snaps)
    FROM teams
),
rates AS (
    SELECT team, 'OL' AS position, ol_snaps AS volume,
           pressured / dropbacks            AS pressure_rate_allowed,
           sacks / dropbacks                AS sack_rate_allowed,
           ybc / carries                    AS ybc_per_carry,
           stuffs / runs                    AS stuff_rate,
           100.0 * ol_penalties / ol_snaps  AS penalties_p100,
           top5_snaps / ol_snaps            AS top5_snap_share
    FROM totals
),
long AS (
    UNPIVOT rates
    ON pressure_rate_allowed, sack_rate_allowed, ybc_per_carry, stuff_rate, penalties_p100, top5_snap_share
    INTO NAME metric VALUE value
),
scored AS (
    SELECT l.*, m.label, m.direction, 'lineman snaps' AS volume_label,   -- 5 linemen x team snaps, roughly
           CASE WHEN m.direction = -1 THEN -l.value ELSE l.value END AS score
    FROM long l JOIN metrics m USING (metric)
)
SELECT team, position, volume, volume_label, metric, label, direction,
       round(value, 3) AS value,
       CASE WHEN team <> 'LEAGUE' THEN
           rank() OVER (PARTITION BY metric, team = 'LEAGUE' ORDER BY score DESC) END AS rank,
       CASE WHEN team <> 'LEAGUE' THEN
           round(100 * percent_rank() OVER (PARTITION BY metric, team = 'LEAGUE' ORDER BY score)) END AS pct
FROM scored
ORDER BY team, metric;
