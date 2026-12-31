module dev

import boards
import db
import sync
import time

struct DevSession {
	token_hash  string
	account_uid string
	expires_at  int
}

struct DevState {
mut:
	mutex           sync.Mutex
	threads         []db.Thread
	posts           []db.Post
	accounts        []db.Account
	aliases         []db.Alias
	sessions        []DevSession
	used_author_ids []string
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

pub fn (mut s Store) create_reply(thread_uid string, reply_to_uid string, body string, author_name string, author_id string) !db.Post {
	now := time.now().format_rfc3339()[..16].replace('T', ' ')
	target := if reply_to_uid == thread_uid { '' } else { reply_to_uid }
	post := db.Post{
		uid:          db.new_uid()!
		thread_uid:   thread_uid
		reply_to_uid: target
		body:         body
		author_name:  author_name
		author_id:    author_id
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

pub fn (mut s Store) create_thread(board_slug string, subject string, body string, author_name string, author_id string) !db.Thread {
	now := time.now().format_rfc3339()[..16].replace('T', ' ')
	mut created := db.Thread{
		uid:              db.new_uid()!
		board_slug:       board_slug
		subject:          subject
		body:             body
		author_name:      author_name
		author_id:        author_id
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

pub fn (mut s Store) create_account(password_hash string, alias string) !db.Account {
	s.state.mutex.lock()
	defer {
		s.state.mutex.unlock()
	}
	now := time.now().format_rfc3339()[..16].replace('T', ' ')
	mut author_id := db.new_author_id()!
	for _ in 0 .. 100 {
		if !s.author_id_used_locked(author_id) {
			break
		}
		author_id = db.new_author_id()!
	}
	if s.author_id_used_locked(author_id) {
		return error('db: could not generate a unique author id')
	}
	account := db.Account{
		uid:           db.new_uid()!
		password_hash: password_hash
		current_alias: alias
		author_id:     author_id
		created_at:    now
	}
	s.state.accounts << account
	if alias != '' {
		s.state.aliases << db.Alias{
			uid:         db.new_uid()!
			account_uid: account.uid
			name:        alias
			created_at:  now
		}
	}
	return account
}

pub fn (s Store) account_by_login(login string) !(db.Account, bool) {
	s.state.mutex.lock()
	defer {
		s.state.mutex.unlock()
	}
	if login == '' {
		return db.Account{}, false
	}
	for account in s.state.accounts {
		if account.author_id == login {
			return account, true
		}
	}
	for alias in s.state.aliases {
		if alias.name.to_lower() == login.to_lower() {
			for account in s.state.accounts {
				if account.uid == alias.account_uid {
					return account, true
				}
			}
		}
	}
	return db.Account{}, false
}

pub fn (mut s Store) rename_alias(account_uid string, alias string) ! {
	s.state.mutex.lock()
	defer {
		s.state.mutex.unlock()
	}
	mut kept := []db.Alias{cap: s.state.aliases.len + 1}
	for existing in s.state.aliases {
		if existing.account_uid != account_uid {
			kept << existing
		}
	}
	if alias != '' {
		kept << db.Alias{
			uid:         db.new_uid()!
			account_uid: account_uid
			name:        alias
			created_at:  time.now().format_rfc3339()[..16].replace('T', ' ')
		}
	}
	s.state.aliases = kept
	for i, account in s.state.accounts {
		if account.uid == account_uid {
			s.state.accounts[i].current_alias = alias
		}
	}
}

// author_id_used_locked reports whether an author id is in use or retired.
// The caller must hold the mutex.
fn (s Store) author_id_used_locked(author_id string) bool {
	for account in s.state.accounts {
		if account.author_id == author_id {
			return true
		}
	}
	for used in s.state.used_author_ids {
		if used == author_id {
			return true
		}
	}
	return false
}

pub fn (mut s Store) delete_account(account_uid string) ! {
	s.state.mutex.lock()
	defer {
		s.state.mutex.unlock()
	}
	mut author_id := ''
	mut kept_accounts := []db.Account{cap: s.state.accounts.len}
	for account in s.state.accounts {
		if account.uid == account_uid {
			author_id = account.author_id
		} else {
			kept_accounts << account
		}
	}
	if author_id == '' {
		return
	}
	s.state.accounts = kept_accounts
	mut kept_aliases := []db.Alias{cap: s.state.aliases.len}
	for alias in s.state.aliases {
		if alias.account_uid != account_uid {
			kept_aliases << alias
		}
	}
	s.state.aliases = kept_aliases
	mut kept_sessions := []DevSession{cap: s.state.sessions.len}
	for session in s.state.sessions {
		if session.account_uid != account_uid {
			kept_sessions << session
		}
	}
	s.state.sessions = kept_sessions
	// Retire the author id so it can never be handed out again.
	s.state.used_author_ids << author_id
}

pub fn (mut s Store) set_password_hash(account_uid string, password_hash string) ! {
	s.state.mutex.lock()
	defer {
		s.state.mutex.unlock()
	}
	for i, account in s.state.accounts {
		if account.uid == account_uid {
			s.state.accounts[i].password_hash = password_hash
		}
	}
}

pub fn (mut s Store) create_session(account_uid string, token_hash string) ! {
	s.state.mutex.lock()
	defer {
		s.state.mutex.unlock()
	}
	s.state.sessions << DevSession{
		token_hash:  token_hash
		account_uid: account_uid
		expires_at:  time.now().add_days(30).unix()
	}
}

pub fn (s Store) account_by_session(token_hash string) !(db.Account, bool) {
	s.state.mutex.lock()
	defer {
		s.state.mutex.unlock()
	}
	now := time.now().unix()
	for session in s.state.sessions {
		if session.token_hash == token_hash && session.expires_at > now {
			for account in s.state.accounts {
				if account.uid == session.account_uid {
					return account, true
				}
			}
		}
	}
	return db.Account{}, false
}

pub fn (mut s Store) delete_session(token_hash string) ! {
	s.state.mutex.lock()
	defer {
		s.state.mutex.unlock()
	}
	mut kept := []DevSession{cap: s.state.sessions.len}
	for session in s.state.sessions {
		if session.token_hash != token_hash {
			kept << session
		}
	}
	s.state.sessions = kept
}
