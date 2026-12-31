module dev

import boards
import db
import sync
import time

struct DevState {
mut:
	mutex   sync.Mutex
	threads []db.Thread
	posts   []db.Post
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
			mut item := s.state.threads[i]
			item.reply_count = s.reply_count_locked(item.uid)
			list << item
		}
	}
	return list
}

// reply_count_locked counts posts on a thread.
// The caller must hold the mutex.
fn (s Store) reply_count_locked(thread_uid string) int {
	mut count := 0
	for post in s.state.posts {
		if post.thread_uid == thread_uid {
			count++
		}
	}
	return count
}

pub fn (s Store) thread_by_uid(uid string) !(db.Thread, bool) {
	s.state.mutex.lock()
	defer {
		s.state.mutex.unlock()
	}
	for item in s.state.threads {
		if item.uid == uid {
			mut found := item
			found.reply_count = s.reply_count_locked(uid)
			return found, true
		}
	}
	return db.Thread{}, false
}

pub fn (s Store) replies(thread_uid string) ![]db.Post {
	s.state.mutex.lock()
	defer {
		s.state.mutex.unlock()
	}
	mut list := []db.Post{}
	for post in s.state.posts {
		if post.thread_uid == thread_uid {
			list << post
		}
	}
	return list
}

pub fn (mut s Store) create_reply(thread_uid string, reply_to_uid string, body string) !db.Post {
	now := time.now().format_rfc3339()[..16].replace('T', ' ')
	target := if reply_to_uid == thread_uid { '' } else { reply_to_uid }
	post := db.Post{
		uid:          db.new_uid()!
		thread_uid:   thread_uid
		reply_to_uid: target
		body:         body
		author_name:  db.anonymous_author_name
		author_id:    db.anonymous_author_id
		created_at:   now
	}
	s.state.mutex.lock()
	s.state.posts << post
	for i, item in s.state.threads {
		if item.uid == thread_uid {
			// Move the bumped thread to the end so newest-first listing puts it first.
			s.state.threads.delete(i)
			mut bumped := item
			bumped.last_activity_at = now
			s.state.threads << bumped
			break
		}
	}
	s.state.mutex.unlock()
	return post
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
		pruned_uid := s.state.threads[oldest].uid
		s.state.threads.delete(oldest)
		mut kept := []db.Post{cap: s.state.posts.len}
		for post in s.state.posts {
			if post.thread_uid != pruned_uid {
				kept << post
			}
		}
		s.state.posts = kept
	}
}
