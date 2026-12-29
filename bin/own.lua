-- Runs inside mpv next to player.lua, for a station made of folders with music:
-- picks what comes next, for ever. The playlist only ever holds the current file,
-- so there is nothing to skip to, and the next one is added just before it ends.
--
-- What gets shuffled is a unit: an album, played in order, or a single track.
-- A round plays every unit once.

local FFPROBE_AT_ONCE = 8
local ALBUM_AT_MOST = 200 -- more files than this in one folder are loose tracks

local name = mp.get_property("force-media-title")
local units, jingles = {}, {}

-- --- The files, as bin/nederradio found them: "albums" or "tracks", then one
-- record per file: kind of folder (s, f or j, see add_folder there), folder,
-- "//", path inside it.

-- Sorts 2 before 10.
local function natural(path)
  return path:lower():gsub("%d+", function(digits)
    digits = digits:gsub("^0+", "")
    return ("%03d%s"):format(#digits, digits)
  end)
end

-- "Album CD1", "Album (Disc 2)" and plain "CD 1" belong to the album around them.
local function split_disc(folder)
  for _, word in ipairs({ "cd", "disc", "disk" }) do
    local from, _, disc = folder:lower():find("%f[%a]" .. word .. "[%s%._%-#]*(%d%d?)%f[%D]")
    if from then return (folder:sub(1, from - 1):gsub("[%s%-_,%(%[]+$", "")), tonumber(disc) end
  end
end

local function read_tracks(list)
  local handle = assert(io.open(list, "rb"))
  local shuffle, records = handle:read("*a"):match("^(%Z*)%z(.*)$")
  handle:close()

  -- Jingles first: a folder of them can also be inside another listed folder.
  local seen, files, in_folder = {}, {}, {}
  for _, wanted in ipairs({ "jingles", "music" }) do
    for record in records:gmatch("%Z+") do
      local kind, folder, inside = record:match("^([sfj])(.-)//(.+)$")
      local path = kind and folder .. "/" .. inside
      local is_jingle = kind == "j" or kind and inside:lower():find("^jingles/")
      if path and not seen[path] and (wanted == "music" or is_jingle) then
        seen[path] = true
        if is_jingle then
          jingles[#jingles + 1] = { path = path }
        else
          local parent = path:match("^(.*)/")
          in_folder[parent] = (in_folder[parent] or 0) + 1
          files[#files + 1] = { path = path, folder = parent, loose = kind == "s" and not inside:find("/", 1, true) }
        end
      end
    end
  end

  local by_key = {}
  for _, file in ipairs(files) do
    local key, disc = file.path, nil
    if shuffle == "albums" and not file.loose and in_folder[file.folder] <= ALBUM_AT_MOST then
      key = file.folder
      local parent, last = key:match("^(.*)/(.*)$")
      local album
      if last then album, disc = split_disc(last) end
      if disc then key = album == "" and parent or parent .. "/" .. album end
    end
    if not by_key[key] then
      by_key[key] = { tracks = {} }
      units[#units + 1] = by_key[key]
    end
    table.insert(by_key[key].tracks, { path = file.path, folder_disc = disc })
  end
end

-- --- Reading tags. Only when a unit is about to play, so a big collection on a
-- slow disk starts as quickly as a small one.

-- Keeps the tracks that can be played, with their disc and track number.
local function probe(tracks, done)
  local good, next_index, left = {}, 1, #tracks
  if left == 0 then return done(good) end
  local function work()
    local track = tracks[next_index]
    next_index = next_index + 1
    if not track then return end
    mp.command_native_async({
      name = "subprocess", playback_only = false, capture_stdout = true, capture_stderr = true,
      args = { "ffprobe", "-v", "warning", "-protocol_whitelist", "file", "-select_streams", "a:0",
        "-show_entries", "stream=index:stream_tags=disc,track:format_tags=disc,track", "-of", "flat", "file:" .. track.path },
    }, function(_, result)
      -- In lower case, because the names of tags come as they are in the file.
      local out = result and result.status == 0 and result.stdout:lower() or ""
      -- Old Windows Media files with DRM decode to noise.
      if out:find("index=", 1, true) and not result.stderr:find("DRM protected", 1, true) then
        track.disc = track.folder_disc or tonumber(out:match('tags%.disc="(%d+)')) or 1
        track.number = tonumber(out:match('tags%.track="(%d+)'))
        good[#good + 1] = track
      end
      -- Only the first time, so that a station that never sounds still ends.
      if not track.probed then mp.commandv("script-message", "still-looking") end
      track.probed = true
      left = left - 1
      if left == 0 then done(good) else work() end
    end)
  end
  for _ = 1, FFPROBE_AT_ONCE do work() end
end

-- By disc and track number. When those are missing or not unique, by file name,
-- with the discs in the order that their folders say.
local function sort_album(tracks)
  local taken, numbered = {}, true
  for _, track in ipairs(tracks) do
    local place = track.number and track.disc * 10000 + track.number
    numbered = numbered and place and not taken[place]
    if place then taken[place] = true end
    track.place, track.name = place, natural(track.path)
  end
  table.sort(tracks, function(a, b)
    if numbered then return a.place < b.place end
    local disc_a, disc_b = a.folder_disc or 1, b.folder_disc or 1
    if disc_a ~= disc_b then return disc_a < disc_b end
    if a.name ~= b.name then return a.name < b.name end
    return a.path < b.path
  end)
end

-- --- What comes next

local seed = 0
local random = assert(io.open("/dev/urandom", "rb"))
for byte in random:read(4):gmatch(".") do seed = seed * 256 + byte:byte() end
random:close()
math.randomseed(seed)

local round = {} -- units still to play, the next one last
local last_unit -- the last one that played
local queue = {} -- tracks left of that unit
local tuned_in = false
local heard = true -- something really played since the round started
local last_jingle

local function drop(unit)
  for i = #units, 1, -1 do
    if units[i] == unit then table.remove(units, i) end
  end
end

local function new_round()
  for i, unit in ipairs(units) do round[i] = unit end
  for i = #round, 2, -1 do
    local j = math.random(i)
    round[i], round[j] = round[j], round[i]
  end
  if round[#round] == last_unit then round[1], round[#round] = round[#round], round[1] end
end

local function jingle(done)
  if #jingles == 0 then return done() end
  local pick = math.random(#jingles)
  if jingles[pick] == last_jingle then pick = pick % #jingles + 1 end
  last_jingle = jingles[pick]
  probe({ last_jingle }, function(good) done(good[1] and good[1].path) end)
end

-- Calls done(path, options, is_jingle), or done() when nothing in the whole
-- station can be played.
local function next_file(done)
  if #queue > 0 then return done(table.remove(queue, 1).path) end
  if #round == 0 then
    if not heard or #units == 0 then return done() end
    heard = false
    new_round()
  end
  local unit = table.remove(round)
  probe(unit.tracks, function(good)
    if #good == 0 then
      drop(unit)
      return next_file(done)
    end
    last_unit = unit.part_of or unit
    sort_album(good)
    queue = good
    if tuned_in then
      return jingle(function(path)
        if path then done(path, nil, true) else next_file(done) end
      end)
    end
    -- Tune in somewhere halfway. The start of this album closes the round, so
    -- that everything gets its turn before anything comes back.
    tuned_in = true
    local missed = { tracks = {}, part_of = unit }
    for _ = 2, math.random(#queue) do table.insert(missed.tracks, table.remove(queue, 1)) end
    if #missed.tracks > 0 and #units > 1 then table.insert(round, 1, missed) end
    done(table.remove(queue, 1).path, { start = math.random(0, 90) .. "%" })
  end)
end

-- --- Playing it

local jingle_added = false

local function add_next(done)
  next_file(function(path, options, is_jingle)
    jingle_added = is_jingle
    if path then
      mp.command_native({ name = "loadfile", url = path, flags = "append-play", options = options })
    else
      mp.commandv("script-message", "give-up")
    end
    done()
  end)
end

mp.add_hook("on_unload", 50, function(hook)
  -- The stop key empties the playlist; without a next file mpv goes away.
  if mp.get_property_number("playlist-count") == 0 then return end
  hook:defer()
  add_next(function() hook:cont() end)
end)

local is_jingle = false
mp.register_event("start-file", function()
  mp.command("playlist-clear") -- all but the current one
  is_jingle = jingle_added
end)
mp.register_event("playback-restart", function() heard = heard or not is_jingle end)

-- The title is for `nederradio status`; media players show the artist by themselves.
mp.register_event("file-loaded", function()
  local artist = mp.get_property("metadata/by-key/artist", "")
  local title = mp.get_property("metadata/by-key/title", "")
  if is_jingle then
    title, artist = "", ""
  elseif artist == "" or title == "" then
    title, artist = mp.get_property("filename/no-ext"), ""
  end
  mp.set_property("user-data/title", artist == "" and title or artist .. " - " .. title)
  mp.set_property("force-media-title", title == "" and name or title)
end)

read_tracks(os.getenv("NEDERRADIO_TRACKS"))
add_next(function() end)
