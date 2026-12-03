-- 07_team_summary.sql
-- One row per team: games played, plays in the sample, and W-L-T record (for the dashboard header).
-- Final score of each game = the highest score reached on any play.

WITH finals AS (
    SELECT game_id, home_team, away_team,
           max(total_home_score) AS home_pts,   -- running score, so its max is the final score
           max(total_away_score) AS away_pts
    FROM pbp
    WHERE season_type = 'REG'
    GROUP BY game_id, home_team, away_team
),
results AS (
    -- Turn each game into two rows: one from each team's point of view
    SELECT home_team AS team, (home_pts > away_pts)::INT AS w, (home_pts < away_pts)::INT AS l, (home_pts = away_pts)::INT AS t FROM finals
    UNION ALL
    SELECT away_team,         (away_pts > home_pts)::INT,      (away_pts < home_pts)::INT,      (away_pts = home_pts)::INT      FROM finals
),
record AS (
    SELECT team, count(*) AS games, sum(w) AS wins, sum(l) AS losses, sum(t) AS ties
    FROM results GROUP BY team
)
SELECT r.team, r.games, r.wins, r.losses, r.ties,
       (SELECT count(*) FROM plays p WHERE p.posteam = r.team) AS plays
FROM record r
ORDER BY r.team;
