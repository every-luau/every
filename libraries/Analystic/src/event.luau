--[=[
	@class Event
	@server

	a custom event: a counter, or a value like a duration or a score

	Roblox keeps 100 event names, so one event with custom fields beats one
	event per variant: `PlantSeed` with a `Plant` field, rather than
	`PlantCabbage` and `PlantTurnip`. something that happens often is counted
	with [Event:count] and sent as one event every 30 seconds

	```lua
	local PlantSeed = Analystic.event("PlantSeed"):set_fields({ "Plant" })
	PlantSeed:log(player, 1, { Plant = "Cabbage" })

	local ZombiesKilled = Analystic.event("ZombiesKilled")
	ZombiesKilled:count(player) -- sent as one event with the sum
	```
]=]

const core = require("./core")

export type Person = core.Person
export type Fields = core.Fields

export type Event = setmetatable<{
	_name: string,
	_fields: { string },
	_used: boolean,
	get_name: (self: Event) -> string,
	set_fields: (self: Event, names: { string }) -> Event,
	log: (self: Event, player: Person, value: number?, fields: Fields?) -> (),
	count: (self: Event, player: Person, amount: number?, fields: Fields?) -> (),
}, { __index: Event, __tostring: (self: Event) -> string }>

const Event = {}
Event.__index = Event

-- how long counts wait before they are sent as one event
const FLUSH_EVERY = 30

-- the counts not sent yet: one per player, event and set of fields
type Count = {
	event: Event,
	player: Player,
	amount: number,
	fields: { [string]: string }?,
}
const counts: { [string]: Count } = {}
local scheduled = false

-- one key per player, event and fields, so counts with other fields add apart
const function count_key(event: Event, player: Player, fields: { [string]: string }?): string
	local key = `{player.UserId}\0{event._name}`
	if fields then
		key ..= `\0{fields.CustomField01 or ""}\0{fields.CustomField02 or ""}\0{fields.CustomField03 or ""}`
	end
	return key
end

const event = {}

-- sends every count, or only those of `player`
function event.flush(player: Player?)
	for key, entry in counts do
		if player == nil or entry.player == player then
			counts[key] = nil
			core.send("LogCustomEvent", entry.player, entry.event._name, entry.amount, entry.fields)
		end
	end
end

function event.new(name: string): Event
	core.claim("event", name, "Analystic.event", 3)
	return setmetatable({
		_name = name,
		_fields = {},
		_used = false,
	}, Event) :: any
end

function event.is(value: any): boolean
	return type(value) == "table" and getmetatable(value) == Event
end

--[=[
	@within Event
	@method get_name
	@return string

	returns the name of the event, as the dashboard shows it
]=]
function Event.get_name(self: Event): string
	return self._name
end

--[=[
	@within Event
	@method set_fields
	@param names { string }
	@return Event
	@error "set_fields comes before the first log" -- the event logged already

	declares the custom fields of the event, 3 at most. a log gives them as
	`{ Plant = "Cabbage" }`, sent as `"Plant - Cabbage"`
]=]
function Event.set_fields(self: Event, names: { string }): Event
	if self._used then
		error(`set_fields comes before the first log of "{self._name}", so every log has the same fields`, 2)
	end
	core.check_field_names(names, "Event:set_fields", 2)
	self._fields = table.clone(names)
	return self
end

--[=[
	@within Event
	@method log
	@server
	@param player Person
	@param value number? -- 1 when left out, which makes a counter
	@param fields { [string]: any }? -- the custom fields declared with set_fields
	@error "logs from the server only" -- called on a client
	@error "needs a player in this server" -- `player` is not in the server

	sends the event now. without a value it counts once, with one the
	dashboard gives its sum, average, minimum and maximum

	```lua
	MissionDuration:log(player, os.clock() - started, { Mission = "Heist" })
	```
]=]
function Event.log(self: Event, player: Person, value: number?, fields: Fields?)
	const found = core.player(player, "Event:log", 2)
	if value ~= nil and (type(value) ~= "number" or value ~= value) then
		error(`Event:log takes a number as the value, got {typeof(value)}`, 2)
	end
	self._used = true
	core.send("LogCustomEvent", found, self._name, value or 1, core.fields(self._fields, fields, "Event:log", 2))
end

--[=[
	@within Event
	@method count
	@server
	@param player Person
	@param amount number? -- 1 when left out
	@param fields { [string]: any }? -- the custom fields declared with set_fields
	@error "logs from the server only" -- called on a client
	@error "needs a player in this server" -- `player` is not in the server

	adds `amount` to a count sent as one event within 30 seconds, when the
	player leaves, or at [Analystic.flush]. counts with other fields are sent
	apart. it keeps something that happens a lot under the rate limit of
	AnalyticsService, which drops what goes past it

	```lua
	humanoid.Died:Connect(function()
		ZombiesKilled:count(killer)
	end)
	```
]=]
function Event.count(self: Event, player: Person, amount: number?, fields: Fields?)
	const found = core.player(player, "Event:count", 2)
	if amount ~= nil and (type(amount) ~= "number" or amount ~= amount) then
		error(`Event:count takes a number as the amount, got {typeof(amount)}`, 2)
	end
	self._used = true

	const mapped = core.fields(self._fields, fields, "Event:count", 2)
	const key = count_key(self, found, mapped)
	const entry = counts[key]
	if entry then
		entry.amount += amount or 1
	else
		counts[key] = { event = self, player = found, amount = amount or 1, fields = mapped }
	end

	if not scheduled then
		scheduled = true
		task.delay(FLUSH_EVERY, function()
			scheduled = false
			event.flush()
		end)
	end
end

function Event.__tostring(self: Event): string
	return `Event({self._name})`
end

return event
