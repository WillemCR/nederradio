-- Loaded into mpv by own.sh: logs every file that opens. In a hook, which mpv waits
-- for: when it plays as fast as it can, an event comes after the next file started.
local log = assert(io.open(os.getenv("NEDERRADIO_TEST_LOG"), "a"))
mp.add_hook("on_preloaded", 50, function()
  log:write(require("mp.utils").format_json({ mp.get_property("path") }), "\n")
  log:flush()
end)
