-- Runs inside mpv, for what only the player itself can see: a stream that never
-- gets going again, and a pause or quit that comes from a media key.

local CURRENT = os.getenv("NEDERRADIO_CURRENT")
local STATE_FILE = os.getenv("NEDERRADIO_STATE_FILE")
local OWN = os.getenv("NEDERRADIO_TRACKS") ~= nil -- plays files, see own.lua
local ADDRESS = not OWN and os.getenv("NEDERRADIO_ID"):find("^own%-") -- a stream the user named
local PATIENCE = 30 -- seconds a station may take to start or to recover
local STEADY = OWN and 1 or 10 -- seconds without a drop after which it counts as recovered

local url = mp.get_property("playlist/0/filename")
local name = mp.get_property("force-media-title")
local pid = require("mp.utils").getpid()
local failed = false

-- Going away on request (stop, a media key, logout) is not an error, so the note
-- about the running player goes too. One that stays behind means: failed.
mp.register_event("end-file", function(event)
  failed = failed or not OWN and (event.reason == "eof" or event.reason == "error")
end)
mp.register_event("shutdown", function()
  if not failed then os.remove(CURRENT) end
end)
local watch
local function give_up()
  failed = true
  watch:kill() -- it asks mpv things, and would wait for the answer
  mp.command("quit")
  -- mpv first waits for its files to close, and a dead disk never does that.
  mp.add_timeout(2, function() os.execute("kill -KILL " .. pid) end)
end
mp.register_script_message("give-up", give_up)

-- ffmpeg reconnects without end to a server that keeps dropping the line.
local steady, waiting = 0, 0
mp.register_script_message("still-looking", function() waiting = 0 end)
mp.enable_messages("warn")
mp.register_event("log-message", function(message)
  if message.text:find("Will reconnect", 1, true) then steady = 0 end
end)
watch = mp.add_periodic_timer(1, function()
  if mp.get_property_bool("pause") then
    steady, waiting = 0, 0
    return
  end
  steady = mp.get_property_bool("core-idle") and 0 or steady + 1
  waiting = steady >= STEADY and 0 or waiting + 1
  if waiting >= PATIENCE then give_up() end
end)

-- Radio is live: after a pause it continues with what is on now, not with the
-- buffer. Files just continue. Touching the state file tells the widget.
local paused = false
mp.observe_property("pause", "bool", function(_, now)
  if now == paused then return end
  paused = now
  if not paused and not OWN then mp.commandv("loadfile", url) end
  mp.commandv("run", "touch", "-c", STATE_FILE)
end)

if OWN then return end

local function letters(text) return (text:lower():gsub("[%c%p%s]", "")) end

-- What is on, or nil. Stations also send news, breaks and slogans as the title. A
-- song is "Artist - Song"; with the station as the artist it is a slogan, or with
-- a third part a programme: "My Station - Breakfast Show - Its Broadcaster".
-- ADWTAG_ is an advert, and so is a web address: "Radio.FM - Music Promo". The user
-- may name an address after an artist, so there the name the stream gives counts.
local function song(title)
  title = title:gsub("%s+", " ")
  local artist, rest = title:match("^ ?(%S.-) %- (.+)$")
  if not artist or letters(title) == "" or letters(title) == letters(name) or artist:find("^ADWTAG_") then return end
  local broadcaster = ADDRESS and mp.get_property("metadata/by-key/icy-name", "") or name
  if broadcaster ~= "" and letters(artist) == letters(broadcaster) then return rest:match("^(.+) %- ") end
  if artist:lower():find("^%S+%.fm$") then return end
  return title
end

-- For `nederradio status`, and for media players: those get the station otherwise.
mp.observe_property("metadata/by-key/icy-title", "string", function(_, title)
  local now = title and song(title)
  mp.set_property("user-data/title", now or "")
  mp.set_property("force-media-title", now or name)
end)
