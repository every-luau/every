--!strict
-- what a page is in the DataStore, and the pure steps on it: making a new one,
-- bringing old data up to the current version, the session lock, the mail
-- `edit` leaves, and the commit ids. nothing here yields, since it runs inside
-- UpdateAsync, which can call it more than once

const changes = require("./changes")
const paths = require("./paths")

-- the format of the record, saved with it
const FORMAT = 1

export type Lock = {
	job: string,
	session: string,
	at: number,
}

export type Metadata = {
	created: number,
	opens: number,
	version: number,
	user_ids: { number },
}

export type Mail = {
	id: string,
	changes: { changes.Change },
}

-- what a transaction writes to a page before it is decided
export type Prepared = {
	tx: string,
	data: any,
	ids: { string },
}

export type Record = {
	format: number,
	data: any,
	meta: Metadata,
	ids: { string },
	mail: { Mail },
	lock: Lock?,
	prepared: Prepared?,
}

-- what a tome tells the steps about itself
export type Setup = {
	schema: any,
	version: number,
	migrations: { [number]: (data: any) -> () },
	ids_kept: number,
}

const record = {}

function record.new(setup: Setup, now: number, user_ids: { number }): Record
	return {
		format = FORMAT,
		data = setup.schema:reconcile(nil),
		meta = { created = now, opens = 0, version = setup.version, user_ids = user_ids },
		ids = {},
		mail = {},
		lock = nil,
		prepared = nil,
	}
end

-- a record read from the DataStore, with every field there. data saved by
-- something else than Tome is taken as the data of a page at version 1
function record.read(setup: Setup, stored: any, now: number, user_ids: { number }): Record
	if type(stored) ~= "table" or stored.format == nil then
		const fresh = record.new(setup, now, user_ids)
		if stored ~= nil then
			fresh.data = stored
			fresh.meta.version = 1
		end
		return fresh
	end
	stored.ids = stored.ids or {}
	stored.mail = stored.mail or {}
	stored.meta = stored.meta or { created = now, opens = 0, version = 1, user_ids = user_ids }
	return stored
end

-- brings the data up to the version of the tome and repairs it with the
-- schema. gives nil and "newer" for data a newer version of the game saved
function record.upgrade(setup: Setup, self: Record): (boolean, string?)
	const version = self.meta.version or 1
	if version > setup.version then
		return false, "newer"
	end
	local data = self.data
	for step = version + 1, setup.version do
		const migrate = setup.migrations[step]
		if migrate then
			migrate(data)
		end
	end
	self.data = setup.schema:reconcile(data)
	self.meta.version = setup.version
	return true, nil
end

-- "free" when nobody holds the record or the lock is older than `expiry`
-- seconds, "mine" when `session` holds it, else "held"
function record.lock_state(self: Record, session: string, now: number, expiry: number): "free" | "mine" | "held"
	const lock = self.lock
	if lock == nil then
		return "free"
	elseif lock.session == session then
		return "mine"
	elseif now - lock.at >= expiry then
		return "free"
	end
	return "held"
end

function record.has_id(self: Record, id: string): boolean
	return table.find(self.ids, id) ~= nil
end

-- keeps `ids` after the ones there, and only the last `kept`
function record.add_ids(self: Record, ids: { string }, kept: number)
	for _, id in ids do
		if not table.find(self.ids, id) then
			table.insert(self.ids, id)
		end
	end
	while #self.ids > kept do
		table.remove(self.ids, 1)
	end
end

-- applies the mail to the data, each letter once, and empties it. a letter
-- that does not fit the data or the schema is dropped. gives the letters kept,
-- and the ones dropped with why
function record.open_mail(setup: Setup, self: Record): ({ Mail }, { { mail: Mail, reason: string } })
	const kept, dropped = {}, {}
	for _, mail in self.mail do
		if record.has_id(self, mail.id) then
			continue
		end
		const data, reason = changes.apply_all(self.data, mail.changes)
		if data == nil then
			table.insert(dropped, { mail = mail, reason = reason :: string })
			continue
		end
		const ok, why = setup.schema:check(data)
		if not ok then
			table.insert(dropped, { mail = mail, reason = why :: string })
			continue
		end
		self.data = data
		record.add_ids(self, { mail.id }, setup.ids_kept)
		table.insert(kept, mail)
	end
	self.mail = {}
	return kept, dropped
end

-- what a decided transaction wrote ends up in the data, or is dropped
function record.settle(self: Record, tx: string, committed: boolean)
	const prepared = self.prepared
	if prepared == nil or prepared.tx ~= tx then
		return
	end
	if committed then
		self.data = prepared.data
		self.ids = prepared.ids
	end
	self.prepared = nil
end

function record.copy(self: Record): Record
	return paths.deep_copy(self)
end

return record
