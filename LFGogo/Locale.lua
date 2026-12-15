local _, ns = ...

-- Every text the player sees goes through L["English text"]. Only English
-- ships; a missing translation falls back to the key itself.
ns.L = setmetatable({}, { __index = function(_, key) return key end })
