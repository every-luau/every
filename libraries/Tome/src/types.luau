--!strict
-- the public types of Tome

const Atom = require(script.Parent.Parent.Atom)
const Connection = require(script.Parent.Parent.Connection)
const Future = require(script.Parent.Parent.Future)
const Schema = require(script.Parent.Parent.Schema)
const Signal = require(script.Parent.Parent.Signal)

export type Atom<T> = Atom.Atom<T>
export type Connection = Connection.Connection
export type Future<T...> = Future.Future<T...>
export type Schema<T> = Schema.Schema<T>
export type Signal<T...> = Signal.Signal<T...>

export type Path = string | { any }
export type Key = Player | number | string
export type CommitState = "pending" | "saved" | "undone"
export type CloseReason = "left" | "removed" | "closed"
export type Reason = "refused" | "busy" | "newer" | "datastore" | "budget" | "closed" | "removed" | "applied"

export type Change = {
	kind: "set" | "update" | "increment" | "decrement" | "insert" | "remove" | "reset",
	path: { any },
	value: any,
	index: number?,
}

export type Metadata = {
	created: number,
	opens: number,
	version: number,
	user_ids: { number },
}

export type Commit = {
	undo: (self: Commit) -> boolean,
	get_name: (self: Commit) -> string?,
	get_id: (self: Commit) -> string,
	get_changes: (self: Commit) -> { Change },
	get_state: (self: Commit) -> CommitState,
}

export type Draft = {
	set_schema: <S>(self: Draft, schema: S) -> Builder<Schema.Infer<S>>,
}

export type Builder<T> = {
	set_players: (self: Builder<T>, players: boolean) -> Builder<T>,
	set_version: (self: Builder<T>, version: number) -> Builder<T>,
	add_migration: (self: Builder<T>, version: number, migrate: (data: any) -> ()) -> Builder<T>,
	set_private_keys: (self: Builder<T>, paths: { Path }) -> Builder<T>,
	set_shared_keys: (self: Builder<T>, paths: { Path }) -> Builder<T>,
	set_autosave: (self: Builder<T>, seconds: number) -> Builder<T>,
	set_ids_kept: (self: Builder<T>, count: number) -> Builder<T>,
	set_kick_message: (self: Builder<T>, message: (reason: Reason) -> string) -> Builder<T>,
	set_mock: (self: Builder<T>, mock: boolean) -> Builder<T>,
	build: (self: Builder<T>) -> Tome<T>,
}

export type Tome<T> = {
	failed: Signal<string, Reason, string>,

	get_name: (self: Tome<T>) -> string,
	get_scope: (self: Tome<T>) -> string?,
	get_schema: (self: Tome<T>) -> Schema<T>,

	open: (self: Tome<T>, key: Key) -> Future<Page<T>>,
	observe: (self: Tome<T>, key: Key | (page: Page<T>) -> any, callback: ((page: Page<T>) -> any)?) -> Connection,

	view: (self: Tome<T>, key: Key) -> Future<T?>,
	edit: (self: Tome<T>, key: Key, callback: (page: Page<T>) -> (), id: string?) -> Future<boolean, Reason?>,
	did_save: (self: Tome<T>, key: Key, id: string) -> Future<boolean>,
	remove: (self: Tome<T>, key: Key) -> Future<()>,
}

export type Page<T> = {
	saved: Signal<{ Commit }>,
	closed: Signal<CloseReason>,

	get_value: (self: Page<T>, path: Path) -> any,
	get_data: (self: Page<T>) -> T,
	get_key: (self: Page<T>) -> string,
	get_player: (self: Page<T>) -> Player?,
	get_metadata: (self: Page<T>) -> Metadata,
	is_open: (self: Page<T>) -> boolean,

	set: (self: Page<T>, path: Path, value: any) -> Page<T>,
	update: (self: Page<T>, path: Path, callback: (value: any) -> any) -> Page<T>,
	increment: (self: Page<T>, path: Path, amount: number) -> Page<T>,
	decrement: (self: Page<T>, path: Path, amount: number) -> Page<T>,
	insert: (self: Page<T>, path: Path, value: any, index: number?) -> Page<T>,
	remove: (self: Page<T>, path: Path, index_or_value: any) -> Page<T>,
	reset: (self: Page<T>, path: Path) -> Page<T>,
	has_changes: (self: Page<T>) -> boolean,
	discard: (self: Page<T>) -> (),

	commit: (self: Page<T>, name: string?, id: string?) -> (Commit?, Reason?),
	commits: (self: Page<T>) -> { Commit },
	undo: (self: Page<T>) -> boolean,

	save: (self: Page<T>) -> Future<boolean>,
	close: (self: Page<T>) -> Future<boolean>,
	close_after_save: (self: Page<T>) -> Page<T>,

	observe: (self: Page<T>, path: Path, callback: (new: any, old: any?) -> ()) -> Connection,
	observe_data: (self: Page<T>, callback: (new: T, old: T?) -> ()) -> Connection,
	observe_inserted: (self: Page<T>, path: Path, callback: (value: any, index: number) -> ()) -> Connection,
	observe_removed: (self: Page<T>, path: Path, callback: (value: any, index: number) -> ()) -> Connection,
	atom: (self: Page<T>, path: Path) -> Atom<any>,

	replicate: (self: Page<T>, players: Player | { Player }) -> Page<T>,
	add_players: (self: Page<T>, players: Player | { Player }) -> Page<T>,
	remove_players: (self: Page<T>, players: Player | { Player }) -> Page<T>,
	unreplicate: (self: Page<T>) -> Page<T>,
	get_players: (self: Page<T>) -> { Player },
	is_replicated_to: (self: Page<T>, player: Player) -> boolean,
}

export type ClientPage<T> = {
	get_key: (self: ClientPage<T>) -> string,
	get_value: (self: ClientPage<T>, path: Path) -> any,
	get_data: (self: ClientPage<T>) -> T,
	observe: (self: ClientPage<T>, path: Path, callback: (new: any, old: any?) -> ()) -> Connection,
	observe_data: (self: ClientPage<T>, callback: (new: T, old: T?) -> ()) -> Connection,
	observe_inserted: (self: ClientPage<T>, path: Path, callback: (value: any, index: number) -> ()) -> Connection,
	observe_removed: (self: ClientPage<T>, path: Path, callback: (value: any, index: number) -> ()) -> Connection,
	atom: (self: ClientPage<T>, path: Path) -> Atom<any>,
	is_destroyed: (self: ClientPage<T>) -> boolean,
}

return nil
