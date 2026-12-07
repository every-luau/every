--[=[
	@class Funnel
	@server

	steps that players go through, to see where they stop

	the onboarding funnel is the first run of a player, once per player:
	[Analystic.onboarding]. other funnels repeat, like a shop or a match:
	[Analystic.funnel], where each pass is a [Run] with its own id. steps are
	named once when the funnel is made, and a step is given by its name or its
	number

	```lua
	local Onboarding = Analystic.onboarding({ "Joined", "Took a quest", "Finished it" })
	Onboarding:step(player, "Joined")

	local Shop = Analystic.funnel("Shop", { "Opened", "Viewed item", "Bought" })
	local run = Shop:start(player)
	run:step("Viewed item")
	```

	:::info
	the dashboard counts a step once per player (onboarding) or once per run,
	so a step logged again is not sent. a step logged before the ones under it
	counts them as done
	:::
]=]

const HttpService = game:GetService("HttpService")

const core = require("./core")

export type Person = core.Person
export type Fields = core.Fields
export type Step = string | number

export type Funnel = setmetatable<{
	_name: string?,
	_steps: { string },
	_fields: { string },
	_used: boolean,
	-- onboarding: the steps each player in the server logged already
	_done: { [Player]: { [number]: true } },
	get_name: (self: Funnel) -> string?,
	get_steps: (self: Funnel) -> { string },
	set_fields: (self: Funnel, names: { string }) -> Funnel,
	step: (self: Funnel, player: Person, step: Step, fields: Fields?) -> (),
	start: (self: Funnel, player: Person, id: string?, fields: Fields?) -> Run,
}, { __index: Funnel, __tostring: (self: Funnel) -> string }>

export type Run = setmetatable<{
	_funnel: Funnel,
	_player: Player,
	_id: string,
	_done: { [number]: true },
	get_id: (self: Run) -> string,
	get_player: (self: Run) -> Player,
	step: (self: Run, step: Step, fields: Fields?) -> (),
}, { __index: Run }>

const Funnel = {}
Funnel.__index = Funnel

const Run = {}
Run.__index = Run

local onboarding_made = false
-- every funnel, to forget a player who leaves
const funnels: { Funnel } = {}

-- the number of `step` in the funnel, or a loud error
const function step_number(self: Funnel, step: Step, said: string): number
	if type(step) == "number" then
		if step < 1 or step > #self._steps or step % 1 ~= 0 then
			error(`{said}: the steps go from 1 to {#self._steps}, got {step}`, 3)
		end
		return step
	elseif type(step) == "string" then
		const index = table.find(self._steps, step)
		if not index then
			error(`{said}: "{step}" is not a step, the steps are "{table.concat(self._steps, `", "`)}"`, 3)
		end
		return index
	end
	error(`{said} needs a step name or number, got {typeof(step)}`, 3)
end

const function check_steps(steps: { string }, said: string)
	if type(steps) ~= "table" or #steps == 0 then
		error(`{said} needs a list of step names, got {typeof(steps)}`, 3)
	end
	if #steps > core.MAX_STEPS then
		error(`{said}: Roblox keeps {core.MAX_STEPS} steps per funnel at most, got {#steps}`, 3)
	end
	for index, step in steps do
		if type(step) ~= "string" or step == "" then
			error(`{said}: step {index} needs a name, got {typeof(step)}`, 3)
		end
		if table.find(steps, step) ~= index then
			error(`{said}: the step "{step}" is there twice`, 3)
		end
	end
end

const function make(name: string?, steps: { string }): Funnel
	const self = setmetatable({
		_name = name,
		_steps = table.clone(steps),
		_fields = {},
		_used = false,
		_done = {},
	}, Funnel) :: any
	table.insert(funnels, self)
	return self
end

const funnel = {}

function funnel.onboarding(steps: { string }): Funnel
	if onboarding_made then
		error("Analystic.onboarding: a game has one onboarding funnel, it is made already", 3)
	end
	check_steps(steps, "Analystic.onboarding")
	core.claim("funnel", "\0onboarding", "Analystic.onboarding", 3)
	onboarding_made = true
	return make(nil, steps)
end

function funnel.new(name: string, steps: { string }): Funnel
	core.claim("funnel", name, "Analystic.funnel", 3)
	check_steps(steps, "Analystic.funnel")
	return make(name, steps)
end

function funnel.is(value: any): boolean
	return type(value) == "table" and getmetatable(value) == Funnel
end

-- forgets what a player who left logged
function funnel.forget(player: Player)
	for _, each in funnels do
		each._done[player] = nil
	end
end

--[=[
	@within Funnel
	@method get_name
	@return string?

	returns the name of the funnel, nil for the onboarding funnel
]=]
function Funnel.get_name(self: Funnel): string?
	return self._name
end

--[=[
	@within Funnel
	@method get_steps
	@return { string }

	returns the names of the steps, in order
]=]
function Funnel.get_steps(self: Funnel): { string }
	return table.clone(self._steps)
end

--[=[
	@within Funnel
	@method set_fields
	@param names { string }
	@return Funnel
	@error "set_fields comes before the first step" -- the funnel logged already

	declares the custom fields of the funnel, 3 at most. the dashboard splits a
	funnel by the fields of its first step, so give them there
]=]
function Funnel.set_fields(self: Funnel, names: { string }): Funnel
	if self._used then
		error("set_fields comes before the first step of a funnel, so every run has the same fields", 2)
	end
	core.check_field_names(names, "Funnel:set_fields", 2)
	self._fields = table.clone(names)
	return self
end

--[=[
	@within Funnel
	@method step
	@server
	@param player Person
	@param step string | number
	@param fields { [string]: any }?
	@error "is for the onboarding funnel" -- the funnel repeats, use Funnel:start
	@error "is not a step" -- `step` is not a step of the funnel
	@error "logs from the server only" -- called on a client

	logs a step of the onboarding funnel for `player`. a step logged already in
	this server is not sent again

	```lua
	Players.PlayerAdded:Connect(function(player)
		Onboarding:step(player, "Joined")
	end)
	```
]=]
function Funnel.step(self: Funnel, player: Person, step: Step, fields: Fields?)
	if self._name ~= nil then
		error(`Funnel:step is for the onboarding funnel, "{self._name}" repeats: use Funnel:start and Run:step`, 2)
	end
	const found = core.player(player, "Funnel:step", 2)
	const number = step_number(self, step, "Funnel:step")
	const mapped = core.fields(self._fields, fields, "Funnel:step", 2)

	local done = self._done[found]
	if not done then
		done = {}
		self._done[found] = done
	end
	if done[number] then
		return
	end
	done[number] = true
	self._used = true

	core.send("LogOnboardingFunnelStepEvent", found, number, self._steps[number], mapped)
end

--[=[
	@within Funnel
	@method start
	@server
	@param player Person
	@param id string? -- the id of the run, a new GUID when left out
	@param fields { [string]: any }? -- the custom fields of the first step
	@return Run
	@error "is for funnels that repeat" -- the onboarding funnel, use Funnel:step
	@error "logs from the server only" -- called on a client

	starts a run of the funnel for `player` and logs its first step. give an
	`id` for a run that lasts across sessions, like the upgrade of one item:
	`` `{player.UserId}:{item_id}` ``

	```lua
	local run = Shop:start(player, nil, { Shop = "Armory" })
	```
]=]
function Funnel.start(self: Funnel, player: Person, id: string?, fields: Fields?): Run
	if self._name == nil then
		error("Funnel:start is for funnels that repeat, the onboarding funnel uses Funnel:step", 2)
	end
	const found = core.player(player, "Funnel:start", 2)
	if id ~= nil and (type(id) ~= "string" or id == "") then
		error(`Funnel:start takes the id of the run as a string, got {typeof(id)}`, 2)
	end
	const mapped = core.fields(self._fields, fields, "Funnel:start", 2)
	self._used = true

	const run: Run = setmetatable({
		_funnel = self,
		_player = found,
		_id = id or HttpService:GenerateGUID(false),
		_done = { [1] = true },
	}, Run) :: any

	core.send("LogFunnelStepEvent", found, self._name, run._id, 1, self._steps[1], mapped)
	return run
end

function Funnel.__tostring(self: Funnel): string
	return `Funnel({self._name or "onboarding"})`
end

--[=[
	@class Run
	@server

	one pass of a player through a funnel that repeats, from [Funnel:start]
]=]

--[=[
	@within Run
	@method get_id
	@return string

	returns the id of the run, the funnel session id of the dashboard
]=]
function Run.get_id(self: Run): string
	return self._id
end

--[=[
	@within Run
	@method get_player
	@return Player

	returns the player of the run
]=]
function Run.get_player(self: Run): Player
	return self._player
end

--[=[
	@within Run
	@method step
	@server
	@param step string | number
	@param fields { [string]: any }?
	@error "is not a step" -- `step` is not a step of the funnel

	logs a step of the run. a step logged already in this run is not sent again

	```lua
	run:step("Viewed item")
	run:step(3)
	```
]=]
function Run.step(self: Run, step: Step, fields: Fields?)
	const owner = self._funnel
	const number = step_number(owner, step, "Run:step")
	const mapped = core.fields(owner._fields, fields, "Run:step", 2)
	if self._done[number] then
		return
	end
	self._done[number] = true

	core.send("LogFunnelStepEvent", self._player, owner._name, self._id, number, owner._steps[number], mapped)
end

return funnel
