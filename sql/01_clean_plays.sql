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
