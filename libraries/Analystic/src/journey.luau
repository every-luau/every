--[=[
	@class Journey
	@server

	the paths players take through something that branches, like a shop
	where they view a sword or an armor before they buy: a funnel goes in one
	line, a journey splits and joins again

	a journey is made of stages, in order, and a stage of nodes: the nodes of a
	stage are choices that count as the same progress. the stages are set up on
	the Creator Hub, in Analytics > Journeys, and given here the same way, so a
	node with a typo throws instead of being dropped by Roblox

	a journey a player goes through once is logged with [Journey:step]. one
	that repeats, like each visit to the shop, is a [Trip] from [Journey:start],
	with its own id

	```lua
	local Store = Analystic.journey("StoreCheckout", {
		"OpenedStore",
		{ "ViewedSword", "ViewedArmor" },
		"PurchasedItem",
	})

	local trip = Store:start(player)
	trip:step("OpenedStore")
	trip:step("ViewedArmor")
	```

	:::info
	Roblox works the stage of a node out from the published journey. a node
	of a stage already passed does not move the player back, and a node of a
	later stage counts the stages between as skipped. a node logged again in
	this server is not sent again
	:::
]=]

const HttpService = game:GetService("HttpService")

const core = require("./core")

export type Person = core.Person
export type Fields = core.Fields
export type Stage = string | { string }

export type Journey = setmetatable<{
	_name: string,
	_stages: { { string } },
	_fields: { string },
	_used: boolean,
	-- the nodes each player in the server logged already, without a trip
	_done: { [Player]: { [string]: true } },
	get_name: (self: Journey) -> string,
	get_stages: (self: Journey) -> { { string } },
	set_fields: (self: Journey, names: { string }) -> Journey,
	step: (self: Journey, player: Person, node: string, fields: Fields?) -> (),
	start: (self: Journey, player: Person, id: string?) -> Trip,
}, { __index: Journey, __tostring: (self: Journey) -> string }>

export type Trip = setmetatable<{
	_journey: Journey,
	_player: Player,
	_id: string,
	_done: { [string]: true },
	get_id: (self: Trip) -> string,
	get_player: (self: Trip) -> Player,
	step: (self: Trip, node: string, fields: Fields?) -> (),
}, { __index: Trip }>

const Journey = {}
Journey.__index = Journey

const Trip = {}
Trip.__index = Trip

-- the limits of the journey editor on the Creator Hub
const MIN_STAGES = 2
const MAX_STAGES = 10
const MAX_NODES = 10
const MAX_NAME = 50

-- what a node name cannot hold: a comma, a double quote, an apostrophe, a line break or a NUL.
-- the apostrophe is built with string.char, fumablox drops the file with one in a string
const FORBIDDEN = "[,\"\r\n\0" .. string.char(39) .. "]"

-- every journey, to forget a player who leaves
const journeys: { Journey } = {}

const function check_name(name: string, said: string)
	if type(name) ~= "string" or name == "" then
		error(`{said} needs a name, got {typeof(name)}`, 4)
	end
	if #name > MAX_NAME then
		error(`{said}: a journey name has {MAX_NAME} characters at most, "{name}" has {#name}`, 4)
	end
	if not string.match(name, "^[%w%.%-_]+$") then
		error(`{said}: a journey name is letters, digits, ".", "-" and "_", got "{name}"`, 4)
	end
	if string.sub(name, 1, 1) == "_" then
		error(`{said}: a journey name cannot start with "_", got "{name}"`, 4)
	end
end

const function check_node(node: any, where: string, said: string)
	if type(node) ~= "string" or node == "" then
		error(`{said}: {where} needs a node name, got {typeof(node)}`, 5)
	end
	if #node > MAX_NAME then
		error(`{said}: a node name has {MAX_NAME} characters at most, "{node}" has {#node}`, 5)
	end
	if string.sub(node, 1, 2) == "__" then
		error(`{said}: a node name cannot start with "__", Roblox keeps it for "__entry__"`, 5)
	end
	if string.find(node, FORBIDDEN) then
		error(`{said}: the node "{node}" holds a comma, a quote, an apostrophe, a line break or a NUL`, 5)
	end
end

-- the stages as lists of node names, a lone name being a stage of one node
const function read_stages(stages: { Stage }, said: string): { { string } }
	if type(stages) ~= "table" then
		error(`{said} needs a list of stages, got {typeof(stages)}`, 4)
	end
	if #stages < MIN_STAGES or #stages > MAX_STAGES then
		error(`{said}: a journey has {MIN_STAGES} to {MAX_STAGES} stages, got {#stages}`, 4)
	end

	const result: { { string } } = {}
	for index, stage in stages do
		const nodes: { string } = if type(stage) == "table" then table.clone(stage) else { stage :: any }
		if #nodes == 0 or #nodes > MAX_NODES then
			error(`{said}: stage {index} needs 1 to {MAX_NODES} nodes, got {#nodes}`, 4)
		end
		for position, node in nodes do
			check_node(node, `node {position} of stage {index}`, said)
			if table.find(nodes, node) ~= position then
				error(`{said}: the node "{node}" is in stage {index} twice`, 4)
			end
		end
		table.insert(result, nodes)
	end
	return result
end

-- `node` once checked against the stages, or a loud error
const function check_known(self: Journey, node: string, said: string)
	if type(node) ~= "string" then
		error(`{said} needs a node name, got {typeof(node)}`, 3)
	end
	for _, nodes in self._stages do
		if table.find(nodes, node) then
			return
		end
	end
	const all: { string } = {}
	for _, nodes in self._stages do
		table.insert(all, table.concat(nodes, `" or "`))
	end
	error(`{said}: "{node}" is not a node of "{self._name}", the stages are "{table.concat(all, `", then "`)}"`, 3)
end

const journey = {}

function journey.new(name: string, stages: { Stage }): Journey
	check_name(name, "Analystic.journey")
	const read = read_stages(stages, "Analystic.journey")
	core.claim("journey", name, "Analystic.journey", 3)

	const self = setmetatable({
		_name = name,
		_stages = read,
		_fields = {},
		_used = false,
		_done = {},
	}, Journey) :: any
	table.insert(journeys, self)
	return self
end

function journey.is(value: any): boolean
	return type(value) == "table" and getmetatable(value) == Journey
end

-- forgets what a player who left logged
function journey.forget(player: Player)
	for _, each in journeys do
		each._done[player] = nil
	end
end

--[=[
	@within Journey
	@method get_name
	@return string

	returns the name of the journey, the one on the Creator Hub
]=]
function Journey.get_name(self: Journey): string
	return self._name
end

--[=[
	@within Journey
	@method get_stages
	@return { { string } }

	returns the stages, in order, each one a list of its nodes
]=]
function Journey.get_stages(self: Journey): { { string } }
	const copy = {}
	for index, nodes in self._stages do
		copy[index] = table.clone(nodes)
	end
	return copy
end

--[=[
	@within Journey
	@method set_fields
	@param names { string }
	@return Journey
	@error "set_fields comes before the first node" -- the journey logged already

	declares the custom fields of the journey, 3 at most. the dashboard filters
	a journey by them
]=]
function Journey.set_fields(self: Journey, names: { string }): Journey
	if self._used then
		error("set_fields comes before the first node of a journey, so every node has the same fields", 2)
	end
	core.check_field_names(names, "Journey:set_fields", 2)
	self._fields = table.clone(names)
	return self
end

--[=[
	@within Journey
	@method step
	@server
	@param player Person
	@param node string
	@param fields { [string]: any }?
	@error "is not a node" -- `node` is in no stage of the journey
	@error "logs from the server only" -- called on a client

	logs that `player` reached `node`, in a journey they go through once. a
	node logged already for them in this server is not sent again. a journey
	that repeats uses [Journey:start]

	```lua
	Tutorial:step(player, "PickedSword")
	```
]=]
function Journey.step(self: Journey, player: Person, node: string, fields: Fields?)
	const found = core.player(player, "Journey:step", 2)
	check_known(self, node, "Journey:step")
	const mapped = core.fields(self._fields, fields, "Journey:step", 2)

	local done = self._done[found]
	if not done then
		done = {}
		self._done[found] = done
	end
	if done[node] then
		return
	end
	done[node] = true
	self._used = true

	core.send("LogJourneyEvent", found, self._name, node, nil, mapped)
end

--[=[
	@within Journey
	@method start
	@server
	@param player Person
	@param id string? -- the id of the trip, a new GUID when left out
	@return Trip
	@error "logs from the server only" -- called on a client

	starts a trip of `player` through the journey, for a journey that repeats.
	nothing is sent until its first [Trip:step]. give an `id` for a trip that
	lasts across sessions, like the upgrade of one item

	```lua
	local trip = Store:start(player)
	```
]=]
function Journey.start(self: Journey, player: Person, id: string?): Trip
	const found = core.player(player, "Journey:start", 2)
	if id ~= nil and (type(id) ~= "string" or id == "") then
		error(`Journey:start takes the id of the trip as a string, got {typeof(id)}`, 2)
	end
	self._used = true

	return setmetatable({
		_journey = self,
		_player = found,
		_id = id or HttpService:GenerateGUID(false),
		_done = {},
	}, Trip) :: any
end

function Journey.__tostring(self: Journey): string
	return `Journey({self._name})`
end

--[=[
	@class Trip
	@server

	one pass of a player through a journey that repeats, from [Journey:start]
]=]

--[=[
	@within Trip
	@method get_id
	@return string

	returns the id of the trip, the journey session id of the dashboard
]=]
function Trip.get_id(self: Trip): string
	return self._id
end

--[=[
	@within Trip
	@method get_player
	@return Player

	returns the player of the trip
]=]
function Trip.get_player(self: Trip): Player
	return self._player
end

--[=[
	@within Trip
	@method step
	@server
	@param node string
	@param fields { [string]: any }?
	@error "is not a node" -- `node` is in no stage of the journey

	logs that the player reached `node` in this trip. a node logged already in
	this trip is not sent again

	```lua
	trip:step("ViewedSword")
	```
]=]
function Trip.step(self: Trip, node: string, fields: Fields?)
	const owner = self._journey
	check_known(owner, node, "Trip:step")
	const mapped = core.fields(owner._fields, fields, "Trip:step", 2)
	if self._done[node] then
		return
	end
	self._done[node] = true

	core.send("LogJourneyEvent", self._player, owner._name, node, self._id, mapped)
end

return journey
