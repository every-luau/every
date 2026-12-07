--!strict

--[=[
	@class Table

	Table has Array, Dictionary and Set objects, and functions that copy, compare, reconcile, sort and print plain tables

	[Table.array], [Table.dictionary] and [Table.set] make an [Array], a
	[Dictionary] or a [Set], objects whose methods change them in place and
	chain. the functions on `Table` itself work on plain tables, return a new
	table and leave the one they get as it is. callbacks get `(value, key)`,
	where the key of an array is its index

	```lua
	local Table = require(path.to.Table)

	local inventory = Table.array({ "sword", "potion", "potion" })
	inventory:push("bow"):remove_duplicates()

	local owned = inventory:to_set()
	print(owned:has("bow")) --> true

	local stats = Table.dictionary({ kills = 0 }):reconcile({ kills = 0, deaths = 0 })
	print(stats) --> Dictionary { deaths = 0, kills = 0 }

	-- plain tables
	local data = Table.reconcile(saved, TEMPLATE)
	local changes = Table.difference(data, before)
	print(Table.repr(data))
	```

	:::info
	an array is a table whose keys are exactly 1 to its length, with no holes.
	[Table.filter] keeps an array an array and a dictionary a dictionary. built
	on [TableUtil](https://github.com/Sleitnick/RbxUtil) by Stephen Leitnick and
	[repr](https://devforum.roblox.com/t/repr-function-for-printing-tables/276575)
	by Ozzypig
	:::

	:::tip
	a method that changes the type of the values, like `map`, returns `any`.
	annotate the result to keep its type: `local names: Table.Array<string> = players:map(get_name)`
	:::
]=]

const classes = require("@self/classes")
const functions = require("@self/functions")

export type Array<T> = classes.Array<T>
export type Dictionary<K, V> = classes.Dictionary<K, V>
export type Set<T> = classes.Set<T>
export type Entry<K, V> = functions.Entry<K, V>
export type ReprOptions = functions.ReprOptions
export type WeakMode = functions.WeakMode
export type Kind = classes.Kind

const Table = table.clone(functions) :: any

Table.array = require("@self/array")
Table.dictionary = require("@self/dictionary")
Table.set = require("@self/set")

--[=[
	@within Table
	@function kind
	@param value any
	@return "array" | "dictionary" | "set" | nil

	returns whether `value` is an [Array], a [Dictionary] or a [Set], or nil for
	anything else, plain tables included

	```lua
	print(Table.kind(Table.set())) --> set
	print(Table.kind({})) --> nil
	```
]=]
Table.kind = classes.kind

return table.freeze(Table) :: typeof(functions) & {
	array: <T>(values: { T }?) -> Array<T>,
	dictionary: <K, V>(entries: { [K]: V }?) -> Dictionary<K, V>,
	set: <T>(values: ({ T } | Set<T>)?) -> Set<T>,
	kind: (value: any) -> Kind?,
}
