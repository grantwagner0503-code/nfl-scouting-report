-- 01_clean_plays.sql
-- Builds a view called `plays`: one row per real offensive run or pass.
-- Every other query reads from this view, so the filtering rules live in ONE place.

CREATE OR REPLACE VIEW plays AS
SELECT
    game_id,
    week,
    posteam,                -- team on offense
    defteam,                -- team on defense
    down,
    ydstogo,                -- yards needed for a first down
    yardline_100,           -- yards from the opponent's end zone (20 or less = red zone)
    play_type,              -- 'pass' or 'run'
    pass_length,            -- 'short' or 'deep' (passes only)
    pass_location,          -- left / middle / right (passes only)
    run_location,           -- left / middle / right (runs only)
    epa,                    -- Expected Points Added by the play
    success,                -- 1 if epa > 0, else 0
    wp,                     -- win probability for the offense
    half_seconds_remaining,
    score_differential,
    -- Dropback = the QB dropped back to pass. This counts sacks AND scrambles
    -- (nflverse labels scrambles as 'run', but they began as pass plays).
    -- We use it for "pass rate" so a scramble isn't mistaken for a called run.
    qb_dropback AS is_dropback,
    -- Outcome flags used by the defensive queries (0/1 each)
    sack,
    interception,
    fumble_lost,
    -- Player-level columns, used by the position queries (13, 14)
    passer_id, passer,          -- QB on the dropback (includes sacks and scrambles)
    rusher_id, rusher,          -- ball carrier
    receiver_id, receiver,      -- targeted player on a pass attempt
    complete_pass, incomplete_pass,
    yards_gained,
    air_yards,                  -- how far the pass travelled past the line of scrimmage
    yards_after_catch,
    cpoe,                       -- completion % over expected (NULL when there was no throw)
    -- Neutral situation: game still competitive AND not the end of a half,
    -- so play-calling reflects real tendencies, not desperation or clock-killing.
    (wp BETWEEN 0.20 AND 0.80 AND half_seconds_remaining > 120) AS is_neutral
FROM pbp
WHERE season_type = 'REG'                 -- regular season only
  AND play_type IN ('pass', 'run')        -- real offensive plays (no punts, kickoffs, no_plays)
  AND qb_kneel = 0 AND qb_spike = 0       -- drop kneel-downs and spikes
  AND posteam IS NOT NULL;                -- safety: every play needs an offense


-- skill_plays: one row per PLAYER per play, tagged with his role and roster position.
-- A single pass play can appear twice: once for the QB ('dropback') and once for the target ('target').
-- Used by 13_offense_players.sql and 14_offense_position_groups.sql.
CREATE OR REPLACE VIEW skill_plays AS
WITH roster AS (
    -- One position per player. The roster can list a player twice, so keep his latest row.
    -- QUALIFY filters on a window function, the way HAVING filters on GROUP BY results.
    SELECT gsis_id, position, full_name
    FROM rosters
    WHERE gsis_id IS NOT NULL
    QUALIFY row_number() OVER (PARTITION BY gsis_id ORDER BY week DESC NULLS LAST) = 1
),
tagged AS (
    -- The QB on every dropback: completions, incompletions, sacks and scrambles
    SELECT 'dropback' AS role, passer_id AS player_id, passer AS player, p.*
    FROM plays p WHERE is_dropback = 1 AND passer_id IS NOT NULL
    UNION ALL
    -- The ball carrier on every designed run (scrambles are dropbacks, so they're excluded)
    SELECT 'carry', rusher_id, rusher, p.*
    FROM plays p WHERE is_dropback = 0 AND rusher_id IS NOT NULL
    UNION ALL
    -- The targeted player on every pass attempt
    SELECT 'target', receiver_id, receiver, p.*
    FROM plays p WHERE receiver_id IS NOT NULL
)
SELECT t.*,
       r.position,                               -- QB, RB, WR, TE ... (NULL if the player isn't on a roster)
       coalesce(r.full_name, t.player) AS player_name   -- "Cam Ward" instead of play-by-play's "C.Ward"
FROM tagged t
LEFT JOIN roster r ON t.player_id = r.gsis_id;


-- def_players: one row per DEFENDER per team, with season totals from three sources:
--   snap_counts (snaps played), pfr_def (Pro Football Reference: pressures, coverage, tackles)
--   and play-by-play (tackles for loss, passes defended). The roster supplies the position group.
-- Sources identify players differently: snap_counts/pfr_def use the PFR id, play-by-play uses the
-- GSIS id; the roster has both, so it's the bridge between them.
-- Used by 15_defense_players.sql and 16_defense_position_groups.sql.
CREATE OR REPLACE VIEW def_players AS
WITH roster AS (
    -- One row per PFR id (latest roster entry)
    SELECT pfr_id, gsis_id, full_name, depth_chart_position,
           team AS current_team, status AS roster_status   -- where he is NOW (ACT, RES = injured reserve, CUT...)
    FROM rosters
    WHERE pfr_id IS NOT NULL
    QUALIFY row_number() OVER (PARTITION BY pfr_id ORDER BY week DESC NULLS LAST) = 1
),
snaps AS (
    -- Snaps per player per team (a traded player gets one row per team)
    SELECT team, pfr_player_id, any_value(player) AS snap_name, any_value(position) AS snap_position,
           sum(defense_snaps) AS snaps
    FROM snap_counts
    WHERE game_type = 'REG' AND defense_snaps > 0
    GROUP BY team, pfr_player_id
),
pfr AS (
    -- Pro Football Reference charting, summed over the season (coalesce: a missing stat counts as 0)
    SELECT team, pfr_player_id,
           sum(coalesce(def_pressures, 0))            AS pressures,
           sum(coalesce(def_sacks, 0))                AS sacks,
           sum(coalesce(def_times_hitqb, 0))          AS qb_hits,
           sum(coalesce(def_tackles_combined, 0))     AS tackles,
           sum(coalesce(def_missed_tackles, 0))       AS missed_tackles,
           sum(coalesce(def_targets, 0))              AS targets,              -- times targeted in coverage
           sum(coalesce(def_completions_allowed, 0))  AS completions_allowed,
           sum(coalesce(def_yards_allowed, 0))        AS yards_allowed,
           sum(coalesce(def_receiving_td_allowed, 0)) AS tds_allowed,
           sum(coalesce(def_ints, 0))                 AS ints
    FROM pfr_def
    WHERE game_type = 'REG'
    GROUP BY team, pfr_player_id
),
pbp_credits AS (
    -- Play-by-play lists up to two players per play for each credit; stack them into one column
    SELECT team, player_id,
           count(*) FILTER (WHERE kind = 'tfl') AS tfl,
           count(*) FILTER (WHERE kind = 'pd')  AS passes_defended
    FROM (
        SELECT defteam AS team, tackle_for_loss_1_player_id AS player_id, 'tfl' AS kind FROM pbp WHERE season_type = 'REG'
        UNION ALL SELECT defteam, tackle_for_loss_2_player_id, 'tfl' FROM pbp WHERE season_type = 'REG'
        UNION ALL SELECT defteam, pass_defense_1_player_id,    'pd'  FROM pbp WHERE season_type = 'REG'
        UNION ALL SELECT defteam, pass_defense_2_player_id,    'pd'  FROM pbp WHERE season_type = 'REG'
    ) credits
    WHERE player_id IS NOT NULL
    GROUP BY team, player_id
),
joined AS (
    SELECT s.team, s.pfr_player_id AS player_id,
           coalesce(r.full_name, s.snap_name) AS player,
           r.current_team, r.roster_status,
           -- Prefer the roster's detailed position (DE, OLB, FS...); fall back to the snap-count position
           CASE WHEN r.depth_chart_position IN ('DE','DT','NT','DL','ILB','MLB','OLB','LB','CB','FS','SS','S','DB')
                THEN r.depth_chart_position ELSE s.snap_position END AS detail_position,
           s.snaps,
           coalesce(p.pressures, 0) AS pressures, coalesce(p.sacks, 0) AS sacks, coalesce(p.qb_hits, 0) AS qb_hits,
           coalesce(p.tackles, 0) AS tackles, coalesce(p.missed_tackles, 0) AS missed_tackles,
           coalesce(p.targets, 0) AS targets, coalesce(p.completions_allowed, 0) AS completions_allowed,
           coalesce(p.yards_allowed, 0) AS yards_allowed, coalesce(p.tds_allowed, 0) AS tds_allowed,
           coalesce(p.ints, 0) AS ints,
           coalesce(c.tfl, 0) AS tfl, coalesce(c.passes_defended, 0) AS passes_defended
    FROM snaps s                                  -- start from snaps: everyone who actually played defense
    LEFT JOIN roster r      ON r.pfr_id = s.pfr_player_id
    LEFT JOIN pfr p         ON p.pfr_player_id = s.pfr_player_id AND p.team = s.team
    LEFT JOIN pbp_credits c ON c.player_id = r.gsis_id AND c.team = s.team   -- bridge: PFR id -> roster -> GSIS id
)
SELECT *,
       -- Five position groups for the dashboard. CASE stops at the first match, so order matters.
       CASE WHEN detail_position IN ('DT','NT','DL')             THEN 'DL'     -- interior line
            WHEN detail_position = 'DE'                          THEN 'EDGE'
            -- "OLB" means an edge rusher in a 3-4 but a coverage linebacker in a 4-3.
            -- Decide by what he actually does: pressures the QB more than he's thrown at -> EDGE.
            WHEN detail_position = 'OLB' AND pressures >= targets THEN 'EDGE'
            WHEN detail_position IN ('ILB','MLB','OLB','LB')     THEN 'LB'
            WHEN detail_position = 'CB'                          THEN 'CB'
            WHEN detail_position IN ('FS','SS','S')              THEN 'S'
       END AS position                                   -- NULL for 'DB' or offensive players on defense
FROM joined;


-- ol_players: one row per OFFENSIVE LINEMAN per team: snaps, share of the team's snaps, penalties.
-- No public data grades individual blocking, so penalties are the one stat we can pin on a lineman.
-- Bridge: snap counts use PFR ids, play-by-play penalties use GSIS ids. The 2026 roster has no PFR id
-- for linemen, so the nflverse `players` master table maps PFR id -> GSIS id instead.
-- Used by 17_ol_players.sql and 18_ol_group.sql.
CREATE OR REPLACE VIEW ol_players AS
WITH ids AS (
    SELECT pfr_id, any_value(gsis_id) AS gsis_id
    FROM players WHERE pfr_id IS NOT NULL AND gsis_id IS NOT NULL
    GROUP BY pfr_id
),
roster AS (
    SELECT gsis_id, full_name, depth_chart_position,
           team AS current_team, status AS roster_status   -- where he is NOW
    FROM rosters WHERE gsis_id IS NOT NULL
    QUALIFY row_number() OVER (PARTITION BY gsis_id ORDER BY week DESC NULLS LAST) = 1
),
linemen AS (
    SELECT team, pfr_player_id, any_value(player) AS snap_name, any_value(position) AS snap_position,
           sum(offense_snaps) AS snaps
    FROM snap_counts
    WHERE game_type = 'REG' AND position IN ('T', 'G', 'C', 'OL') AND offense_snaps > 0
    GROUP BY team, pfr_player_id
),
team_snaps AS (
    -- A team's offensive snaps = in each game, the most snaps anyone played (someone plays every snap)
    SELECT team, sum(game_snaps) AS team_snaps
    FROM (SELECT team, game_id, max(offense_snaps) AS game_snaps
          FROM snap_counts WHERE game_type = 'REG' GROUP BY team, game_id)
    GROUP BY team
),
penalties AS (
    -- Every flag on a player, counted for the team he plays for
    SELECT penalty_team AS team, penalty_player_id AS gsis_id,
           count(*)                                                AS penalties,
           count(*) FILTER (WHERE penalty_type = 'Offensive Holding') AS holds,
           count(*) FILTER (WHERE penalty_type = 'False Start')       AS false_starts
    FROM pbp
    WHERE season_type = 'REG' AND penalty = 1 AND penalty_player_id IS NOT NULL
    GROUP BY penalty_team, penalty_player_id
)
SELECT l.team, l.pfr_player_id AS player_id,
       coalesce(r.full_name, l.snap_name) AS player,
       coalesce(r.depth_chart_position, l.snap_position) AS detail_position,   -- T, G or C
       r.current_team, r.roster_status,
       l.snaps, t.team_snaps,
       coalesce(p.penalties, 0) AS penalties, coalesce(p.holds, 0) AS holds,
       coalesce(p.false_starts, 0) AS false_starts
FROM linemen l
JOIN team_snaps t      ON t.team = l.team
LEFT JOIN ids i        ON i.pfr_id = l.pfr_player_id
LEFT JOIN roster r     ON r.gsis_id = i.gsis_id
LEFT JOIN penalties p  ON p.gsis_id = i.gsis_id AND p.team = l.team;
