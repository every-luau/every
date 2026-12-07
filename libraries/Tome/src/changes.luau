--!strict
-- a change is one write on a page, kept as data so a commit can list it and
-- `edit` can leave it in the mail of a page another server holds. applying one
-- is the same everywhere: on a page, in a save, in a transaction

const paths = require("./paths")

export type Kind = "set" | "update" | "increment" | "decrement" | "insert" | "remove" | "reset"

-- `value` is what was set, the amount, or what was inserted or removed.
-- `index` is where an insert or a remove happened
export type Change = {
	kind: Kind,
	path: { any },
	value: any,
	index: number?,
}

const changes = {}

-- applies `change` to `data`. gives false and why when it does not fit the
-- data, and the index an insert used
function changes.apply(data: any, change: Change): (boolean, string?, number?)
	const path = change.path
	const kind = change.kind

	if kind == "set" or kind == "update" or kind == "reset" then
		const parent, missing = paths.parent(data, path)
		if parent == nil then
			return false, `there is no table at "{missing}"`, nil
		end
		parent[path[#path]] = paths.deep_copy(change.value)
		return true, nil, nil
	elseif kind == "increment" or kind == "decrement" then
		const parent, missing = paths.parent(data, path)
		if parent == nil then
			return false, `there is no table at "{missing}"`, nil
		end
		const current = parent[path[#path]]
		if type(current) ~= "number" then
			return false, `{kind} needs a number at "{paths.to_string(path)}", there is a {typeof(current)}`, nil
		end
		parent[path[#path]] = if kind == "increment" then current + change.value else current - change.value
		return true, nil, nil
	end

	const array = paths.get(data, path)
	if type(array) ~= "table" then
		return false, `there is no array at "{paths.to_string(path)}"`, nil
	end
	if kind == "insert" then
		const index = change.index or #array + 1
		if index < 1 or index > #array + 1 or index % 1 ~= 0 then
			return false, `insert takes an index from 1 to {#array + 1}, got {index}`, nil
		end
		table.insert(array, index, paths.deep_copy(change.value))
		return true, nil, index
	end

	const index = change.index :: number
	if index < 1 or index > #array or index % 1 ~= 0 then
		return false, `remove takes an index from 1 to {#array}, got {index}`, nil
	end
	table.remove(array, index)
	return true, nil, nil
end

-- applies every change to a copy of `data`, or gives nil and why at the first
-- that does not fit
function changes.apply_all(data: any, list: { Change }): (any, string?)
	const copy = paths.deep_copy(data)
	for _, change in list do
		const ok, reason = changes.apply(copy, change)
		if not ok then
			return nil, reason
		end
	end
	return copy, nil
end

-- the schema of the value at `path`, as far as structs go: nil past an array,
-- a map or a leaf, where the schema no longer names its keys. `known` is false
-- when a struct on the way has no such field
function changes.schema_at(schema: any, path: { any }): (any, boolean)
	local node = schema
	for _, key in path do
		const fields = node._fields
		if fields == nil then
			return nil, true
		end
		node = fields[key]
		if node == nil then
			return nil, false
		end
	end
	return node, true
end

return changes
