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
	// create_thread stores a new anonymous thread and returns it.
	// Boards keep at most max_threads_per_board active threads.
	create_thread(board_slug string, subject string, body string) !Thread
}
