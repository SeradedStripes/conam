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

	const thread_columns = "uid, board_slug, subject, body, author_name, author_id, to_char(created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD HH24:MI'), to_char(last_activity_at AT TIME ZONE 'UTC', 'YYYY-MM-DD HH24:MI'), (SELECT count(*) FROM posts WHERE posts.thread_uid = threads.uid)"

	pub fn (c Client) threads(board_slug string) ![]Thread {
		rows := c.pool.exec_param_many('SELECT ${thread_columns} FROM threads WHERE board_slug = $1 ORDER BY last_activity_at DESC, created_at DESC',
			[board_slug])!
		mut list := []Thread{cap: rows.len}
		for row in rows {
			list << thread_from_row(row)
		}
		return list
	}

	pub fn (c Client) create_thread(board_slug string, subject string, body string) !Thread {
		uid := new_uid()!
		c.pool.exec_param_many('INSERT INTO threads (uid, board_slug, subject, body, author_name, author_id) VALUES ($1, $2, $3, $4, $5, $6)',
			[uid, board_slug, subject, body, anonymous_author_name, anonymous_author_id])!
		c.pool.exec_param_many('DELETE FROM threads WHERE board_slug = $1 AND uid NOT IN (SELECT uid FROM threads WHERE board_slug = $1 ORDER BY last_activity_at DESC, created_at DESC LIMIT $2)',
			[board_slug, max_threads_per_board.str()])!
		created, found := c.thread_by_uid(uid)!
		if !found {
			return error('db: thread insert returned no row')
		}
		return created
	}

	fn thread_from_row(row pg.Row) Thread {
		return Thread{
			uid:              row.val(0)
			board_slug:       row.val(1)
			subject:          row.val(2)
			body:             row.val(3)
			author_name:      row.val(4)
			author_id:        row.val(5)
			created_at:       row.val(6)
			last_activity_at: row.val(7)
			reply_count:      row.val(8).int()
		}
	}

	pub fn (c Client) thread_by_uid(uid string) !(Thread, bool) {
		rows := c.pool.exec_param_many('SELECT ${thread_columns} FROM threads WHERE uid = $1', [uid])!
		if rows.len == 0 {
			return Thread{}, false
		}
		return thread_from_row(rows[0]), true
	}

	pub fn (c Client) replies(thread_uid string) ![]Post {
		rows := c.pool.exec_param_many("SELECT uid, thread_uid, coalesce(reply_to_uid, ''), body, author_name, author_id, to_char(created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD HH24:MI') FROM posts WHERE thread_uid = $1 ORDER BY created_at ASC, uid ASC",
			[thread_uid])!
		mut list := []Post{cap: rows.len}
		for row in rows {
			list << post_from_row(row)
		}
		return list
	}

	pub fn (c Client) create_reply(thread_uid string, reply_to_uid string, body string) !Post {
		uid := new_uid()!
		target := if reply_to_uid == thread_uid { '' } else { reply_to_uid }
		rows := c.pool.exec_param_many("INSERT INTO posts (uid, thread_uid, reply_to_uid, body, author_name, author_id) VALUES ($1, $2, NULLIF($3, ''), $4, $5, $6) RETURNING uid, thread_uid, coalesce(reply_to_uid, ''), body, author_name, author_id, to_char(created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD HH24:MI')",
			[uid, thread_uid, target, body, anonymous_author_name, anonymous_author_id])!
		if rows.len == 0 {
			return error('db: reply insert returned no row')
		}
		c.pool.exec_param_many('UPDATE threads SET last_activity_at = now() WHERE uid = $1', [thread_uid])!
		return post_from_row(rows[0])
	}

	fn post_from_row(row pg.Row) Post {
		return Post{
			uid:          row.val(0)
			thread_uid:   row.val(1)
			reply_to_uid: row.val(2)
			body:         row.val(3)
			author_name:  row.val(4)
			author_id:    row.val(5)
			created_at:   row.val(6)
		}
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

	pub fn (c Client) threads(_board_slug string) ![]Thread {
		return error(not_compiled_in)
	}

	pub fn (c Client) create_thread(_board_slug string, _subject string, _body string) !Thread {
		return error(not_compiled_in)
	}

	pub fn (c Client) thread_by_uid(_uid string) !(Thread, bool) {
		return error(not_compiled_in)
	}

	pub fn (c Client) replies(_thread_uid string) ![]Post {
		return error(not_compiled_in)
	}

	pub fn (c Client) create_reply(_thread_uid string, _reply_to_uid string, _body string) !Post {
		return error(not_compiled_in)
	}
}
