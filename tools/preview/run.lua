-- luajit tools/preview/run.lua <addonDir> <adapter.lua> <scene.lua> <out.json>
-- Loads the fake client and the addon, logs in, runs one scene and writes
-- the frame dump as JSON. Problems go to stderr; the report lines at the end
-- list globals and methods the stub did not know.

local addonDir, adapterPath, scenePath, outPath = ...
local here = debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$") or "."

math.randomseed(42)
dofile(here .. "/stub.lua")
dofile(here .. "/api.lua")
local S = _G.S

local name = S.loadAddon(addonDir)
S.fire("PLAYER_LOGIN")
S.fire("PLAYER_ENTERING_WORLD", true, false)
S.fire("UPDATE_BINDINGS")
S.flush(1)

local A = dofile(adapterPath)
rawset(_G, "A", A)
if A.setup then A.setup() end
S.flush(1)

local ok, err = xpcall(function() dofile(scenePath) end, debug.traceback)
if not ok then io.stderr:write("scene: " .. tostring(err) .. "\n") end
S.flush(1)

local dump = S.dump()
dump.addon = name
dump.prints = S.prints
local fh = assert(io.open(outPath, "w"))
fh:write(S.json(dump))
fh:close()

local function keys(t) local o = {}; for k in pairs(t) do o[#o + 1] = k end; table.sort(o); return o end
local mg, mm = keys(S.missingGlobals), keys(S.missingMethods)
if #mg > 0 then io.stderr:write("undefined globals read: " .. table.concat(mg, ", ") .. "\n") end
if #mm > 0 then io.stderr:write("unknown methods (no-op): " .. table.concat(mm, ", ") .. "\n") end
