-- Motion Nudge: MIDI control for Premiere Pro (Hammerspoon 1).
-- Replace everything in ~/.hammerspoon/init.lua with this file, fill in the settings, Reload Config.
-- Needs the Motion Nudge panel open in Premiere. Works only while Premiere is the frontmost app.
--
-- Every incoming MIDI message is printed in the Hammerspoon Console (menu bar icon > Console),
-- so turn each knob / press each button and read its number there.

------------------------------------------------------------------ settings
local DEVICE  = "X-TOUCH MINI"
local CHANNEL = nil                        -- nil = any channel (knobs only)

local KNOBS = {
  --        CC number            per step   right turn does
  position_x = { cc = 16,   amount = 5 },   -- +5 px  -> clip moves right   (left turn: 5 px left)
  position_y = { cc = 17,   amount = 5 },   -- +5 px  -> clip moves down    (left turn: 5 px up)
  scale      = { cc = 18,   amount = -1 },  -- -1 %   -> smaller            (left turn: +1 %)
  rotation   = { cc = 19,   amount = 1 },   -- +1 deg -> clockwise          (left turn: 1 deg anticlockwise)
}

-- Hold a button to change the size of every knob step
local FAST_NOTE = 84          -- hold: steps 5x bigger
local FAST_MULTIPLIER = 5
local SLOW_NOTE = 85          -- hold: steps 5x smaller
local SLOW_DIVIDER = 5

-- Fader + button: hold EXPOSURE_NOTE and move the fader to change Lumetri Color > Exposure.
-- Relative: starts from the clip's current exposure, only the fader's movement counts.
-- Moving the fader without the button does nothing (the script just remembers where it is).
local EXPOSURE_NOTE = 45
local EXPOSURE_PER_FULL_FADER = 10   -- exposure change for the fader's whole travel (bottom -> top)
local FADER_MAX     = 16256          -- value the fader sends at the very top

-- How your knobs send values:
--   "relative"  1..63 = right, 65..127 = left   (X-Touch Mini in MC mode)  <- your knobs
--   "offset64"  every message is 64 +/- n
--   "center64"  counts up/down from 64 and snaps back to 64 when you let go
--   "absolute"  normal 0..127 knob with an end stop
local MODE = "relative"

-- How many knob messages make one step. Raise it if the knob feels too fast.
local VALUES_PER_STEP = 1

-- Only for "center64": sends 64 back to the knob after every turn. Leave false for MC mode.
local RECENTER = false

local PRINT_MIDI = true    -- set false once everything is set up
------------------------------------------------------------------

local PORT = 37710
local AXIS = { position_x = "dx", position_y = "dy", scale = "ds", rotation = "dr" }
local byCC = {}
for name, k in pairs(KNOBS) do if k.cc then byCC[k.cc] = { name = name, amount = k.amount } end end

local pending = { dx = 0, dy = 0, ds = 0, dr = 0 }
local pendingExposure = 0
local lastFader = nil
local counters = {}
local last = {}
local busy = false
local fastHeld = false
local slowHeld = false
local exposureHeld = false

-- Returns how many steps the knob moved (+ = right, - = left).
local function delta(cc, v)
  if MODE == "center64" then
    local prev = last[cc] or 64
    last[cc] = v
    if v == 64 then return 0 end          -- knob released: snaps back to center, not a turn
    if v == 127 and prev == 127 then return 1 end   -- stuck at the top but still turning
    if v == 0 and prev == 0 then return -1 end      -- stuck at the bottom but still turning
    return v - prev
  elseif MODE == "relative" then
    if v == 0 or v == 64 then return 0 end
    return v < 64 and 1 or -1
  elseif MODE == "offset64" then
    if v == 64 then return 0 end
    return v > 64 and 1 or -1
  else -- absolute
    local prev = last[cc]; last[cc] = v
    if prev == nil then return 0 end
    return v - prev
  end
end

-- Sends everything collected so far as one request; fast knob turns / fader moves are combined.
local function flush()
  if busy then return end
  local nothing = pending.dx == 0 and pending.dy == 0 and pending.ds == 0 and pending.dr == 0
  if nothing and pendingExposure == 0 then return end
  local q = string.format("dx=%g&dy=%g&ds=%g&dr=%g", pending.dx, pending.dy, pending.ds, pending.dr)
  if pendingExposure ~= 0 then q = q .. string.format("&de=%.4f", pendingExposure) end
  pending = { dx = 0, dy = 0, ds = 0, dr = 0 }
  pendingExposure = 0
  busy = true
  hs.http.asyncGet("http://127.0.0.1:" .. PORT .. "/adjust?" .. q, nil, function(status, body)
    busy = false
    if status < 0 then hs.alert.show("Motion Nudge panel not open in Premiere")
    elseif status ~= 200 then hs.alert.show(body or "Motion Nudge failed") end
    flush()
  end)
end

local function premiereFront()
  local app = hs.application.frontmostApplication()
  return app ~= nil and app:name():find("Premiere") ~= nil
end

local function stepMultiplier()
  local m = 1
  if fastHeld then m = m * FAST_MULTIPLIER end
  if slowHeld then m = m / SLOW_DIVIDER end
  return m
end

local function onMidi(midiObj, deviceName, commandType, _, meta)
  if PRINT_MIDI then
    if commandType == "noteOn" or commandType == "noteOff" then
      print(string.format('MIDI  %s  channel=%s  note=%d  velocity=%d',
        commandType, tostring(meta.channel), meta.note, meta.velocity))
    elseif commandType == "controlChange" then
      print(string.format('MIDI  knob  channel=%s  CC=%d  value=%d',
        tostring(meta.channel), meta.controllerNumber, meta.controllerValue))
    else
      print('MIDI  ' .. tostring(commandType) .. '  ' .. hs.inspect(meta))
    end
  end

  -- Hold buttons: pressed = noteOn with velocity > 0, released = velocity 0 (or noteOff)
  if commandType == "noteOn" or commandType == "noteOff" then
    local down = (commandType == "noteOn" and meta.velocity > 0)
    if meta.note == FAST_NOTE then fastHeld = down end
    if meta.note == SLOW_NOTE then slowHeld = down end
    if meta.note == EXPOSURE_NOTE then exposureHeld = down end
    return
  end

  -- Fader: always remember its position; change exposure only by how far it moved
  -- while the exposure button is held
  if commandType == "pitchWheelChange" then
    local pos = meta.pitchChange or 0
    local prev = lastFader
    lastFader = pos
    if prev == nil or not exposureHeld or not premiereFront() then return end
    local moved = (pos - prev) / FADER_MAX
    if moved == 0 then return end
    pendingExposure = pendingExposure + moved * EXPOSURE_PER_FULL_FADER
    flush()
    return
  end

  if commandType ~= "controlChange" then return end
  local cc, v, ch = meta.controllerNumber, meta.controllerValue, meta.channel

  local knob = byCC[cc]
  if not knob then return end
  if CHANNEL ~= nil and ch ~= CHANNEL then return end
  if not premiereFront() then return end

  local d = delta(cc, v)
  if d == 0 then return end
  if RECENTER and MODE == "center64" then
    last[cc] = 64
    midiObj:sendCommand("controlChange", { channel = ch, controllerNumber = cc, controllerValue = 64 })
  end
  -- add up knob messages; every VALUES_PER_STEP of them makes one step
  local c = counters[cc] or 0
  if (c > 0 and d < 0) or (c < 0 and d > 0) then c = 0 end  -- direction changed: start over
  c = c + d
  local steps = (c >= 0) and math.floor(c / VALUES_PER_STEP) or -math.floor(-c / VALUES_PER_STEP)
  counters[cc] = c - steps * VALUES_PER_STEP
  if steps == 0 then return end

  local axis = AXIS[knob.name]
  pending[axis] = pending[axis] + steps * knob.amount * stepMultiplier()
  flush()
end

motionNudgeMidi = {}
if PRINT_MIDI then print("Motion Nudge: MIDI devices found: " .. hs.inspect(hs.midi.devices())) end
local names = (DEVICE == "YOUR MIDI DEVICE NAME") and hs.midi.devices() or { DEVICE }
for _, name in ipairs(names) do
  local m = hs.midi.new(name)
  if m then m:callback(onMidi); table.insert(motionNudgeMidi, m)
  else hs.alert.show("Motion Nudge: MIDI device not found: " .. name) end
end
