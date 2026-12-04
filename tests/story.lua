-- Headless test of the story screens (src/story.c, plan step 2.7) for Mesen2 (--testRunner).
-- A text screen follows the title and every result card: the intro, one per era, one before the boss
-- and one after it. A or Start is ignored for STORY_SKIP_FRAMES, then it advances to the map (or, after
-- the boss, to the ending screen).
local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")
local u8, check, wait, press, wait_until, tuning, STATE = T.import("u8 check wait press wait_until tuning STATE")
local BOOT_FRAMES, REACT_FRAMES, STATE_FRAMES = T.import("BOOT_FRAMES REACT_FRAMES STATE_FRAMES")

local SKIP = tuning("STORY_SKIP_FRAMES")
local TAP_FRAMES = 2
local MAX_RUN_FRAMES = 12000
local BOSS_EPOCH = 4

local function state() return u8("game_state") end
local function on_story() return state() == STATE.STORY end
local function text(s) return T.on_screen(s) end
-- A story screen has every glyph it draws, no sprite and the prompt at the bottom.
local function well_formed(name)
  check(T.blank_glyphs() == "", name .. ": every character has a glyph (blank: '" .. T.blank_glyphs() .. "')")
  check(T.max_sprites_per_scanline() == 0, name .. ": the story screen has no sprites")
  check(text("PRESS A OR START"), name .. ": it says how to go on")
end
-- The story screen has ignored the pad long enough: Start advances it.
local function go_on() wait(SKIP + REACT_FRAMES); press({start = true}, TAP_FRAMES); wait(REACT_FRAMES) end

local function body()
  wait(BOOT_FRAMES)
  check(state() == STATE.TITLE, "boots to the title screen")

  -- Start on the title: the intro screen. A is ignored at first; Start goes to the first era's story,
  -- Start again to the map.
  press({start = true}, 3)
  check(wait_until(on_story, STATE_FRAMES), "Start on the title screen shows the intro story")
  wait(REACT_FRAMES)
  check(text("2054: BLACKBOX CORP") and text("CLOSED SOURCE. NO FUTURE."), "the intro names the evil corp and the stakes")
  well_formed("intro")
  T.shot("story-intro")
  press({a = true}, TAP_FRAMES)
  wait(REACT_FRAMES)
  check(on_story() and text("2054: BLACKBOX CORP"), "a story screen ignores A at first")
  go_on()
  check(T.wait_until(function() return text("1990: UNIX LABS") end, STATE_FRAMES), "Start shows the first era's story")
  well_formed("1990")
  T.shot("story-1990")
  go_on()
  check(T.wait_until(function() return state() == STATE.MAP end, STATE_FRAMES), "Start leads from the stories to the map")

  -- Each result card shows the story of the era it is about to enter, and of the boss before it.
  local stories = {
    { epoch = 0, text = "2000: DOT-COM FARM" },
    { epoch = 1, text = "2010: CLOUD CLEANROOM" },
    { epoch = 2, text = "2020: AI EDGE" },
    { epoch = 3, text = "PULL THE PLUG." },
  }
  for _, s in ipairs(stories) do
    T.poke(T.sym.game_state, STATE.RESULT)
    T.poke(T.sym.epoch, s.epoch)
    wait(REACT_FRAMES)                       -- the previous tap must be seen released first
    press({a = true}, TAP_FRAMES)
    check(wait_until(on_story, STATE_FRAMES), "the result of era " .. (s.epoch + 1) .. " shows a story screen")
    wait(REACT_FRAMES)
    check(text(s.text), "the story belongs to the next stop (want '" .. s.text .. "')")
    if s.epoch == 3 then check(text("2054: BLACKBOX CORP"), "the boss's story names the evil corp") end
    well_formed("story of era " .. (s.epoch + 1))
    go_on()
    check(T.wait_until(function() return state() == STATE.MAP end, STATE_FRAMES), "Start leads to the next map")
  end

  -- The last result card shows the ending story; Start then shows the TO BE CONTINUED screen.
  T.poke(T.sym.game_state, STATE.RESULT)
  T.poke(T.sym.epoch, BOSS_EPOCH)
  wait(REACT_FRAMES)
  press({a = true}, TAP_FRAMES)
  check(wait_until(on_story, STATE_FRAMES), "the boss result shows the ending story")
  wait(REACT_FRAMES)
  check(text("BLACKBOX CORP FALLS.") and text("TO BE CONTINUED."), "the ending closes the story")
  well_formed("ending")
  T.shot("story-ending")
  go_on()
  check(T.wait_until(function() return state() == STATE.GAMEOVER end, STATE_FRAMES), "Start after the ending shows the last screen")
  wait(REACT_FRAMES)
  check(T.nt_text(1, 6, #"TO BE CONTINUED") == "TO BE CONTINUED", "the last screen is TO BE CONTINUED")
end

T.run(body, MAX_RUN_FRAMES)
