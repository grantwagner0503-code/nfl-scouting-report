-- 17_ol_players.sql
-- Offensive linemen, one row per lineman per stat: playing time and penalties, with a percentile
-- among qualified linemen (250+ snaps; fewer penalties = higher percentile).
-- Public data can't grade individual blocking, so this table is deliberately limited to what
-- can be pinned on one player. Blocking quality is measured for the line as a group in 18_ol_group.sql.
-- Same output columns as 13_offense_players.sql, so the dashboard treats OL like any other position.
-- Needs the `ol_players` view from 01_clean_plays.sql.

WITH metrics(metric, label, direction) AS (
    VALUES ('penalties_p100',    'Penalties per 100 snaps',    -1),
           ('holds_p100',        'Holding calls per 100 snaps', -1),
           ('false_starts_p100', 'False starts per 100 snaps', -1),
           ('snap_share',        'Share of team snaps',         0)    -- playing time: style, not judged
),
rates AS (
    SELECT team, 'OL' AS position, detail_position, player_id, player, current_team, roster_status,
           snaps AS volume,
           100.0 * penalties    / snaps AS penalties_p100,
           100.0 * holds        / snaps AS holds_p100,
           100.0 * false_starts / snaps AS false_starts_p100,
           snaps / team_snaps           AS snap_share
    FROM ol_players
),
long AS (
    UNPIVOT rates ON penalties_p100, holds_p100, false_starts_p100, snap_share
    INTO NAME metric VALUE value
),
scored AS (
    SELECT l.*, m.label, m.direction, 'snaps' AS volume_label,
           l.volume >= 250 AS qualified
    FROM long l JOIN metrics m USING (metric)
    WHERE l.volume >= 50
)
SELECT team, position, detail_position, player_id, player, current_team, roster_status,
       volume, volume_label, qualified,
       metric, label, direction,
       round(value, 3) AS value,
       -- Lower is better for penalties, so rank on -value. Many linemen tie at 0 penalties;
       -- PERCENT_RANK gives tied players the same percentile.
       CASE WHEN qualified THEN
           round(100 * percent_rank() OVER (
               PARTITION BY metric, qualified
               ORDER BY CASE WHEN direction = -1 THEN -value ELSE value END))
       END AS pct
FROM scored
ORDER BY team, volume DESC, player, metric;
