--!strict
-- the time Tome goes by, in seconds: `os.time` for what is saved, so every
-- server agrees, moved by `offset` in tests

const clock = { offset = 0 }

function clock.now(): number
	return os.time() + clock.offset
end

return clock
