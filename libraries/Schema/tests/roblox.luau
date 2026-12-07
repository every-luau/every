--!strict
-- Points `script.Parent.Lync` at the stand-in in `tests/lync.luau`, since the
-- real Lync needs the Roblox engine that lest's native backend does not have,
-- and `script.Parent.Table` at the Table library next to this one.

local globals = _G :: any
globals.script = {
	Parent = {
		Lync = "../tests/lync",
		Table = "../../Table/src",
	},
}

return nil
