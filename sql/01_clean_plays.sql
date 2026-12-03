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
    -- Neutral situation: game still competitive AND not the end of a half,
    -- so play-calling reflects real tendencies, not desperation or clock-killing.
    (wp BETWEEN 0.20 AND 0.80 AND half_seconds_remaining > 120) AS is_neutral
FROM pbp
WHERE season_type = 'REG'                 -- regular season only
  AND play_type IN ('pass', 'run')        -- real offensive plays (no punts, kickoffs, no_plays)
  AND qb_kneel = 0 AND qb_spike = 0       -- drop kneel-downs and spikes
  AND posteam IS NOT NULL;                -- safety: every play needs an offense
