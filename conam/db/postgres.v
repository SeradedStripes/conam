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

	pub fn (c Client) create_thread(board_slug string, subject string, body string, author_name string, author_id string) !Thread {
		uid := new_uid()!
		c.pool.exec_param_many('INSERT INTO threads (uid, board_slug, subject, body, author_name, author_id) VALUES ($1, $2, $3, $4, $5, $6)',
			[uid, board_slug, subject, body, author_name, author_id])!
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

	pub fn (c Client) create_reply(thread_uid string, reply_to_uid string, body string, author_name string, author_id string) !Post {
		uid := new_uid()!
		target := if reply_to_uid == thread_uid { '' } else { reply_to_uid }
		rows := c.pool.exec_param_many("INSERT INTO posts (uid, thread_uid, reply_to_uid, body, author_name, author_id) VALUES ($1, $2, NULLIF($3, ''), $4, $5, $6) RETURNING uid, thread_uid, coalesce(reply_to_uid, ''), body, author_name, author_id, to_char(created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD HH24:MI')",
			[uid, thread_uid, target, body, author_name, author_id])!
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

	const account_columns = "a.uid, a.password_hash, a.current_alias, a.author_id, to_char(a.created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD HH24:MI')"

	fn account_from_row(row pg.Row) Account {
		return Account{
			uid:           row.val(0)
			password_hash: row.val(1)
			current_alias: row.val(2)
			author_id:     row.val(3)
			created_at:    row.val(4)
		}
	}

	pub fn (c Client) create_account(password_hash string, alias string) !Account {
		mut author_id := new_author_id()!
		for _ in 0 .. 100 {
			if !(c.author_id_used(author_id)!) {
				break
			}
			author_id = new_author_id()!
		}
		if c.author_id_used(author_id)! {
			return error('db: could not generate a unique author id')
		}
		uid := new_uid()!
		c.pool.exec_param_many('INSERT INTO accounts (uid, password_hash, current_alias, author_id) VALUES ($1, $2, $3, $4)',
			[uid, password_hash, alias, author_id])!
		if alias != '' {
			c.pool.exec_param_many('INSERT INTO aliases (uid, account_uid, name) VALUES ($1, $2, $3)',
				[new_uid()!, uid, alias])!
		}
		rows := c.pool.exec_param_many('SELECT ${account_columns} FROM accounts a WHERE a.uid = $1', [uid])!
		if rows.len == 0 {
			return error('db: account insert returned no row')
		}
		return account_from_row(rows[0])
	}

	pub fn (c Client) account_by_login(login string) !(Account, bool) {
		if login == '' {
			return Account{}, false
		}
		rows := c.pool.exec_param_many("SELECT ${account_columns} FROM accounts a WHERE a.author_id = $1 OR (a.current_alias <> '' AND lower(a.current_alias) = lower($1)) ORDER BY a.created_at ASC LIMIT 1",
			[login])!
		if rows.len == 0 {
			return Account{}, false
		}
		return account_from_row(rows[0]), true
	}

	pub fn (c Client) rename_alias(account_uid string, alias string) ! {
		c.pool.exec_param_many('DELETE FROM aliases WHERE account_uid = $1', [account_uid])!
		if alias != '' {
			c.pool.exec_param_many('INSERT INTO aliases (uid, account_uid, name) VALUES ($1, $2, $3)',
				[new_uid()!, account_uid, alias])!
		}
		c.pool.exec_param_many('UPDATE accounts SET current_alias = $1 WHERE uid = $2', [
			alias,
			account_uid,
		])!
	}

	// author_id_used reports whether an author id is in use or retired.
	fn (c Client) author_id_used(author_id string) !bool {
		mut rows := c.pool.exec_param_many('SELECT uid FROM accounts WHERE author_id = $1', [author_id])!
		if rows.len > 0 {
			return true
		}
		rows = c.pool.exec_param_many('SELECT author_id FROM used_author_ids WHERE author_id = $1', [author_id])!
		return rows.len > 0
	}

	pub fn (c Client) delete_account(account_uid string) ! {
		rows := c.pool.exec_param_many('SELECT author_id FROM accounts WHERE uid = $1', [account_uid])!
		if rows.len == 0 {
			return
		}
		// Retire the author id first so it can never be handed out again.
		c.pool.exec_param_many('INSERT INTO used_author_ids (author_id) VALUES ($1) ON CONFLICT DO NOTHING',
			[rows[0].val(0)])!
		c.pool.exec_param_many('DELETE FROM accounts WHERE uid = $1', [account_uid])!
	}

	pub fn (c Client) set_password_hash(account_uid string, password_hash string) ! {
		c.pool.exec_param_many('UPDATE accounts SET password_hash = $1 WHERE uid = $2', [
			password_hash,
			account_uid,
		])!
	}

	pub fn (c Client) create_session(account_uid string, token_hash string) ! {
		c.pool.exec_param_many('INSERT INTO sessions (token_hash, account_uid) VALUES ($1, $2)',
			[token_hash, account_uid])!
	}

	pub fn (c Client) account_by_session(token_hash string) !(Account, bool) {
		rows := c.pool.exec_param_many("SELECT ${account_columns} FROM sessions s JOIN accounts a ON a.uid = s.account_uid WHERE s.token_hash = $1 AND s.expires_at > now()",
			[token_hash])!
		if rows.len == 0 {
			return Account{}, false
		}
		return account_from_row(rows[0]), true
	}

	pub fn (c Client) delete_session(token_hash string) ! {
		c.pool.exec_param_many('DELETE FROM sessions WHERE token_hash = $1', [token_hash])!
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

	pub fn (c Client) create_thread(_board_slug string, _subject string, _body string, _author_name string, _author_id string) !Thread {
		return error(not_compiled_in)
	}

	pub fn (c Client) thread_by_uid(_uid string) !(Thread, bool) {
		return error(not_compiled_in)
	}

	pub fn (c Client) replies(_thread_uid string) ![]Post {
		return error(not_compiled_in)
	}

	pub fn (c Client) create_reply(_thread_uid string, _reply_to_uid string, _body string, _author_name string, _author_id string) !Post {
		return error(not_compiled_in)
	}

	pub fn (c Client) create_account(_password_hash string, _alias string) !Account {
		return error(not_compiled_in)
	}

	pub fn (c Client) account_by_login(_login string) !(Account, bool) {
		return error(not_compiled_in)
	}

	pub fn (c Client) rename_alias(_account_uid string, _alias string) ! {
		return error(not_compiled_in)
	}

	pub fn (c Client) delete_account(_account_uid string) ! {
		return error(not_compiled_in)
	}

	pub fn (c Client) set_password_hash(_account_uid string, _password_hash string) ! {
		return error(not_compiled_in)
	}

	pub fn (c Client) create_session(_account_uid string, _token_hash string) ! {
		return error(not_compiled_in)
	}

	pub fn (c Client) account_by_session(_token_hash string) !(Account, bool) {
		return error(not_compiled_in)
	}

	pub fn (c Client) delete_session(_token_hash string) ! {
		return error(not_compiled_in)
	}
}
