module dev

import boards
import db
import sync
import time

struct DevState {
mut:
	mutex   sync.Mutex
	threads []db.Thread
}

// Store is an in-memory store for local development.
// It is not persistent and is only used when no database is configured.
pub struct Store {
mut:
	state &DevState
}

pub fn new_store() Store {
	return Store{
		state: &DevState{
			mutex: sync.new_mutex()
		}
	}
}

pub fn (s Store) boards() ![]boards.Board {
	return boards.initial_boards()
}

pub fn (s Store) board_by_slug(slug string) !(boards.Board, bool) {
	board := boards.by_slug(slug) or { return boards.Board{}, false }
	return board, true
}

pub fn (mut s Store) threads(board_slug string) ![]db.Thread {
	s.state.mutex.lock()
	defer {
		s.state.mutex.unlock()
	}
	mut list := []db.Thread{}
	for i := s.state.threads.len - 1; i >= 0; i-- {
		if s.state.threads[i].board_slug == board_slug {
			list << s.state.threads[i]
		}
	}
	return list
}

pub fn (mut s Store) create_thread(board_slug string, subject string, body string) !db.Thread {
	now := time.now().format_rfc3339()[..16].replace('T', ' ')
	mut created := db.Thread{
		uid:              db.new_uid()!
		board_slug:       board_slug
		subject:          subject
		body:             body
		author_name:      db.anonymous_author_name
		author_id:        db.anonymous_author_id
		created_at:       now
		last_activity_at: now
	}
	s.state.mutex.lock()
	s.state.threads << created
	s.prune_locked(board_slug)
	s.state.mutex.unlock()
	return created
}

// prune_locked drops the oldest threads on a board past the slot limit.
// The caller must hold the mutex.
fn (mut s Store) prune_locked(board_slug string) {
	for {
		mut count := 0
		mut oldest := -1
		for i, item in s.state.threads {
			if item.board_slug == board_slug {
				count++
				if oldest < 0 {
					oldest = i
				}
			}
		}
		if count <= db.max_threads_per_board || oldest < 0 {
			return
		}
		s.state.threads.delete(oldest)
	}
}
