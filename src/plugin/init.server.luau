if not plugin then
    warn("Must be ran as a local plugin")
    return
end

local Main = require(script.Main)
Main.init(plugin)
