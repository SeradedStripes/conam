module db

import boards

// Store is the persistence surface the rest of Conam depends on.
// It is deliberately backend-agnostic, with no SQL dialect in its signatures.
// PostgreSQL is the current engine (see postgres.v and migrations/).
// A future in-house engine only has to implement this interface, plus the
// init step its constructor performs, and no caller has to change.
// board_by_slug returns found=false (and no error) when the slug is unknown,
// so callers can tell a missing board apart from a failed query.
pub interface Store {
mut:
	boards() ![]boards.Board
	board_by_slug(slug string) !(boards.Board, bool)
	// threads returns a board's threads, most recent activity first.
	threads(board_slug string) ![]Thread
	// create_thread stores a new thread sent as the given author.
	// Boards keep at most max_threads_per_board active threads.
	create_thread(board_slug string, subject string, body string, author_name string, author_id string) !Thread
	// thread_by_uid returns the thread plus found.
	// found is false when the uid is unknown.
	thread_by_uid(uid string) !(Thread, bool)
	// replies returns a thread's replies, oldest first.
	replies(thread_uid string) ![]Post
	// create_reply stores a reply sent as the given author and bumps the thread.
	// A reply_to_uid of '' (or the thread uid) targets the opening post.
	create_reply(thread_uid string, reply_to_uid string, body string, author_name string, author_id string) !Post
	// create_account registers an account with its one alias.
	// Duplicate aliases are allowed across accounts.
	create_account(password_hash string, alias string) !Account
	// account_by_login finds an account by its numeric author id, or by alias.
	// Duplicate aliases resolve to the earliest matching account.
	// found is false when no account matches.
	account_by_login(login string) !(Account, bool)
	// rename_alias changes an account's one alias, or clears it with ''.
	rename_alias(account_uid string, alias string) !
	// delete_account permanently removes an account.
	// Its author id is retired and must never be handed out again.
	delete_account(account_uid string) !
	// set_password_hash replaces an account's stored password hash.
	set_password_hash(account_uid string, password_hash string) !
	// create_session stores a hashed session token for an account.
	create_session(account_uid string, token_hash string) !
	// account_by_session finds the account behind a hashed session token.
	// found is false for unknown or expired tokens.
	account_by_session(token_hash string) !(Account, bool)
	// delete_session forgets one hashed session token.
	delete_session(token_hash string) !
}
