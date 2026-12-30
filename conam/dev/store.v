module dev

import boards

// Store is an in-memory store for local development.
// It is not persistent and is only used when no database is configured.
pub struct Store {}

pub fn new_store() Store {
	return Store{}
}

pub fn (s Store) boards() ![]boards.Board {
	return boards.initial_boards()
}

pub fn (s Store) board_by_slug(slug string) !(boards.Board, bool) {
	board := boards.by_slug(slug) or { return boards.Board{}, false }
	return board, true
}
