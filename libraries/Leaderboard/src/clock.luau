--!strict
-- the time a leaderboard goes by, in milliseconds since 1970, the same on every
-- server: a score keeps it, and of two equal values the older one ranks first.
-- tests replace `now`

const clock = {}

function clock.now(): number
	return DateTime.now().UnixTimestampMillis
end

return clock
