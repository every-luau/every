--!strict
-- a DataStoreService and a MessagingService kept in memory, for Studio without
-- API access and for tests. one for the whole server, shared by every tome, the
-- way the real services are. values go in and out as copies, like real ones

const paths = require("./paths")

type Entry = { value: any }

const stores: { [string]: { [string]: Entry } } = {}
const topics: { [string]: { (message: any) -> () } } = {}

-- the calls that fail on purpose, for tests: each failing call takes one
local failures = 0
-- how long each request takes, for tests of what happens meanwhile
local latency = 0
-- the UpdateAsync calls whose transform runs twice, the first time on a value
-- another server changes before the write, as Roblox does on a conflict
local conflicts = 0
local between: ((value: any) -> any)? = nil
-- whether MessagingService delivers, off to play a server that stopped answering
local delivering = true

const mock = {}

const function attempt()
	if latency > 0 then
		task.wait(latency)
	end
	if failures > 0 then
		failures -= 1
		error("mock DataStore: this request failed on purpose", 0)
	end
end

const function store_of(name: string, scope: string): { [string]: Entry }
	const id = `{name}/{scope}`
	local entries = stores[id]
	if not entries then
		entries = {}
		stores[id] = entries
	end
	return entries
end

const function new_store(name: string, scope: string): any
	const entries = store_of(name, scope)
	const store = {}

	function store.GetAsync(_: any, key: string): any
		attempt()
		const entry = entries[key]
		return if entry then paths.deep_copy(entry.value) else nil
	end

	function store.UpdateAsync(_: any, key: string, transform: (any, any) -> any): any
		attempt()
		local entry = entries[key]
		if conflicts > 0 then
			conflicts -= 1
			transform(if entry then paths.deep_copy(entry.value) else nil, nil)
			if between then
				const changed = between(if entry then paths.deep_copy(entry.value) else nil)
				entries[key] = if changed == nil then nil else { value = paths.deep_copy(changed) }
			end
			entry = entries[key]
		end
		const new = transform(if entry then paths.deep_copy(entry.value) else nil, nil)
		if new == nil then
			return nil
		end
		entries[key] = { value = paths.deep_copy(new) }
		return paths.deep_copy(new)
	end

	function store.SetAsync(_: any, key: string, value: any)
		attempt()
		entries[key] = { value = paths.deep_copy(value) }
	end

	function store.RemoveAsync(_: any, key: string): any
		attempt()
		const entry = entries[key]
		entries[key] = nil
		return if entry then entry.value else nil
	end

	return store
end

mock.DataStoreService = {
	GetDataStore = function(_: any, name: string, scope: string?): any
		return new_store(name, scope or "global")
	end,
	GetRequestBudgetForRequestType = function(): number
		return 1000
	end,
}

mock.MessagingService = {
	SubscribeAsync = function(_: any, topic: string, callback: (message: any) -> ()): any
		const listeners = topics[topic] or {}
		topics[topic] = listeners
		table.insert(listeners, callback)
		return {
			Disconnect = function()
				const index = table.find(listeners, callback)
				if index then
					table.remove(listeners, index)
				end
			end,
		}
	end,
	PublishAsync = function(_: any, topic: string, data: any)
		if not delivering then
			return
		end
		for _, callback in table.clone(topics[topic] or {}) do
			task.spawn(callback, { Data = paths.deep_copy(data), Sent = os.time() })
		end
	end,
}

-- the value under `key`, for tests and tools
function mock.read(name: string, scope: string, key: string): any
	const entry = store_of(name, scope)[key]
	return if entry then paths.deep_copy(entry.value) else nil
end

-- writes `value` under `key` as another server would
function mock.write(name: string, scope: string, key: string, value: any)
	store_of(name, scope)[key] = if value == nil then nil else { value = paths.deep_copy(value) }
end

-- makes the next `count` requests fail
function mock.fail(count: number)
	failures = count
end

-- makes each request take `seconds`
function mock.set_latency(seconds: number)
	latency = seconds
end

-- makes the transform of the next `count` UpdateAsync calls run twice. in
-- between, `change` plays another server: it takes the value and gives the one
-- it wrote
function mock.conflict(count: number, change: ((value: any) -> any)?)
	conflicts = count
	between = change
end

-- stops or starts delivering messages
function mock.set_delivering(on: boolean)
	delivering = on
end

-- forgets everything
function mock.clear()
	table.clear(stores)
	failures = 0
	latency = 0
	conflicts = 0
	between = nil
	delivering = true
end

return mock
