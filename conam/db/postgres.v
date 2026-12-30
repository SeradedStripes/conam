module db

// The PostgreSQL engine is opt-in via the `conam_pg` compile-time flag.
$if conam_pg ? {
	import boards
	import db.pg

	const migrations_table = 'CREATE TABLE IF NOT EXISTS schema_migrations (
		version INTEGER PRIMARY KEY,
		name TEXT NOT NULL,
		applied_at TIMESTAMPTZ NOT NULL DEFAULT now()
	)'

	// Client is the PostgreSQL-backed Store.
	pub struct Client {
	pub mut:
		conninfo string
		pool     &pg.DB = unsafe { nil }
	}

	// new_postgres connects to PostgreSQL and fails fast on a bad connection string.
	pub fn new_postgres(conninfo string) !Client {
		if conninfo.trim_space() == '' {
			return error('db: connection string is empty')
		}
		mut pool := pg.connect_with_conninfo(conninfo)!
		return Client{
			conninfo: conninfo
			pool:     pool
		}
	}

	// init applies any pending schema migrations.
	// Each migration runs in one transaction on one pinned connection.
	pub fn (c Client) init() ! {
		mut conn := c.pool.conn()!
		defer {
			conn.close() or {}
		}
		conn.exec(migrations_table)!
		rows := conn.exec('SELECT version FROM schema_migrations ORDER BY version')!
		mut applied := map[int]bool{}
		for row in rows {
			applied[row.val(0).int()] = true
		}
		migration_list := migrations()
		mut previous := 0
		for migration in migration_list {
			if migration.version <= previous {
				return error('migration versions must increase: ${migration.version} after ${previous}')
			}
			previous = migration.version
		}
		for migration in migration_list {
			if applied[migration.version] {
				continue
			}
			statements := split_sql_statements(migration.source)
			if statements.len == 0 {
				return error('migration ${migration.version} (${migration.name}) has no statements')
			}
			conn.exec('BEGIN')!
			for statement in statements {
				conn.exec(statement) or {
					conn.exec('ROLLBACK') or {}
					return error('migration ${migration.version} (${migration.name}) failed: ${err}')
				}
			}
			conn.exec_param_many('INSERT INTO schema_migrations (version, name) VALUES ($1, $2)',
				[migration.version.str(), migration.name]) or {
				conn.exec('ROLLBACK') or {}
				return error('migration ${migration.version} (${migration.name}) failed: ${err}')
			}
			conn.exec('COMMIT')!
		}
	}

	// ping verifies that a pooled connection is alive.
	pub fn (c Client) ping() !bool {
		return c.pool.validate()
	}

	// close shuts down the connection pool.
	pub fn (c Client) close() ! {
		c.pool.close()!
	}

	pub fn (c Client) boards() ![]boards.Board {
		rows := c.pool.exec('SELECT slug, name, description, donor_only_threads FROM boards ORDER BY sort_order, slug')!
		mut list := []boards.Board{cap: rows.len}
		for row in rows {
			list << board_from_row(row)
		}
		return list
	}

	pub fn (c Client) board_by_slug(slug string) !(boards.Board, bool) {
		rows := c.pool.exec_param_many('SELECT slug, name, description, donor_only_threads FROM boards WHERE slug = $1',
			[slug])!
		if rows.len == 0 {
			return boards.Board{}, false
		}
		return board_from_row(rows[0]), true
	}

	fn board_from_row(row pg.Row) boards.Board {
		return boards.Board{
			slug:               row.val(0)
			name:               row.val(1)
			description:        row.val(2)
			donor_only_threads: pg_bool(row.val(3))
		}
	}

	// pg_bool reads a PostgreSQL boolean as returned in text format (`t`/`f`).
	fn pg_bool(value string) bool {
		return value == 't' || value == 'true' || value == 'TRUE' || value == '1'
	}
} $else {
	import boards

	// Client is the stub used when the `conam_pg` flag is absent.
	// Every operation reports that the driver is not compiled in.
	pub struct Client {
	pub mut:
		conninfo string
	}

	const not_compiled_in = 'db: postgres driver not compiled in; rebuild with -d conam_pg'

	pub fn new_postgres(_conninfo string) !Client {
		return error(not_compiled_in)
	}

	pub fn (c Client) init() ! {
		return error(not_compiled_in)
	}

	pub fn (c Client) ping() !bool {
		return error(not_compiled_in)
	}

	pub fn (c Client) close() ! {
		return error(not_compiled_in)
	}

	pub fn (c Client) boards() ![]boards.Board {
		return error(not_compiled_in)
	}

	pub fn (c Client) board_by_slug(_slug string) !(boards.Board, bool) {
		return error(not_compiled_in)
	}
}
