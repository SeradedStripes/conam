module web

import boards
import db
import net.http

struct TestStore {
mut:
	fail            bool
	threads         map[string][]db.Thread
	posts           map[string][]db.Post
	accounts        map[string]db.Account
	aliases         map[string][]db.Alias
	sessions        map[string]string
	used_author_ids []string
}

fn new_test_store() TestStore {
	return TestStore{
		threads:         map[string][]db.Thread{}
		posts:           map[string][]db.Post{}
		accounts:        map[string]db.Account{}
		aliases:         map[string][]db.Alias{}
		sessions:        map[string]string{}
		used_author_ids: []string{}
	}
}

fn (s TestStore) boards() ![]boards.Board {
	if s.fail {
		return error('store failure')
	}
	return boards.initial_boards()
}

fn (s TestStore) board_by_slug(slug string) !(boards.Board, bool) {
	if s.fail {
		return error('store failure')
	}
	board := boards.by_slug(slug) or { return boards.Board{}, false }
	return board, true
}

fn (s TestStore) threads(board_slug string) ![]db.Thread {
	if s.fail {
		return error('store failure')
	}
	stored := s.threads[board_slug] or { []db.Thread{} }
	mut list := []db.Thread{cap: stored.len}
	for i := stored.len - 1; i >= 0; i-- {
		mut item := stored[i]
		item.reply_count = (s.posts[item.uid] or { []db.Post{} }).len
		list << item
	}
	return list
}

fn (mut s TestStore) create_thread(board_slug string, subject string, body string, author_name string, author_id string) !db.Thread {
	if s.fail {
		return error('store failure')
	}
	created := db.Thread{
		uid:              'test-uid-${s.threads[board_slug].len}'
		board_slug:       board_slug
		subject:          subject
		body:             body
		author_name:      author_name
		author_id:        author_id
		created_at:       '2026-12-31 12:00'
		last_activity_at: '2026-12-31 12:00'
	}
	mut stored := s.threads[board_slug] or { []db.Thread{} }
	stored << created
	s.threads[board_slug] = stored
	return created
}

fn (s TestStore) thread_by_uid(uid string) !(db.Thread, bool) {
	if s.fail {
		return error('store failure')
	}
	for _, list in s.threads {
		for item in list {
			if item.uid == uid {
				mut found := item
				found.reply_count = (s.posts[uid] or { []db.Post{} }).len
				return found, true
			}
		}
	}
	return db.Thread{}, false
}

fn (s TestStore) replies(thread_uid string) ![]db.Post {
	if s.fail {
		return error('store failure')
	}
	return s.posts[thread_uid] or { []db.Post{} }
}

fn (mut s TestStore) create_reply(thread_uid string, reply_to_uid string, body string, author_name string, author_id string) !db.Post {
	if s.fail {
		return error('store failure')
	}
	post := db.Post{
		uid:          'test-post-${(s.posts[thread_uid] or { []db.Post{} }).len}'
		thread_uid:   thread_uid
		reply_to_uid: if reply_to_uid == thread_uid { '' } else { reply_to_uid }
		body:         body
		author_name:  author_name
		author_id:    author_id
		created_at:   '2026-12-31 12:05'
	}
	mut stored := s.posts[thread_uid] or { []db.Post{} }
	stored << post
	s.posts[thread_uid] = stored
	// Bump the thread to the end of its board list.
	mut bump_slug := ''
	mut bump_index := -1
	mut bump_item := db.Thread{}
	for board_slug, list in s.threads {
		for i, item in list {
			if item.uid == thread_uid {
				bump_slug = board_slug
				bump_index = i
				bump_item = item
			}
		}
	}
	if bump_index >= 0 {
		mut moved := s.threads[bump_slug].clone()
		moved.delete(bump_index)
		moved << bump_item
		s.threads[bump_slug] = moved
	}
	return post
}

fn (mut s TestStore) create_account(password_hash string, alias string) !db.Account {
	if s.fail {
		return error('store failure')
	}
	mut author_id := db.new_author_id()!
	for _ in 0 .. 100 {
		if !s.author_id_used(author_id) {
			break
		}
		author_id = db.new_author_id()!
	}
	if s.author_id_used(author_id) {
		return error('store failure')
	}
	uid := 'test-account-${s.accounts.len}'
	account := db.Account{
		uid:           uid
		password_hash: password_hash
		current_alias: alias
		author_id:     author_id
		created_at:    '2026-12-31 12:00'
	}
	s.accounts[uid] = account
	if alias != '' {
		s.aliases[uid] = [
			db.Alias{
				uid:         'alias-${alias.to_lower()}'
				account_uid: uid
				name:        alias
				created_at:  '2026-12-31 12:00'
			},
		]
	} else {
		s.aliases[uid] = []db.Alias{}
	}
	return account
}

fn (s TestStore) account_by_login(login string) !(db.Account, bool) {
	if s.fail {
		return error('store failure')
	}
	if login == '' {
		return db.Account{}, false
	}
	for _, account in s.accounts {
		if account.author_id == login {
			return account, true
		}
	}
	for _, list in s.aliases {
		for alias in list {
			if alias.name.to_lower() == login.to_lower() {
				return s.accounts[alias.account_uid], true
			}
		}
	}
	return db.Account{}, false
}

fn (mut s TestStore) rename_alias(account_uid string, alias string) ! {
	if s.fail {
		return error('store failure')
	}
	if alias != '' {
		s.aliases[account_uid] = [
			db.Alias{
				uid:         'alias-${alias.to_lower()}'
				account_uid: account_uid
				name:        alias
				created_at:  '2026-12-31 12:00'
			},
		]
	} else {
		s.aliases[account_uid] = []db.Alias{}
	}
	mut account := s.accounts[account_uid]
	account.current_alias = alias
	s.accounts[account_uid] = account
}

fn (s TestStore) author_id_used(author_id string) bool {
	for _, account in s.accounts {
		if account.author_id == author_id {
			return true
		}
	}
	for used in s.used_author_ids {
		if used == author_id {
			return true
		}
	}
	return false
}

fn (mut s TestStore) delete_account(account_uid string) ! {
	if s.fail {
		return error('store failure')
	}
	account := s.accounts[account_uid] or { return }
	s.accounts.delete(account_uid)
	s.aliases.delete(account_uid)
	for token_hash, owner in s.sessions.clone() {
		if owner == account_uid {
			s.sessions.delete(token_hash)
		}
	}
	// Retire the author id so it can never be handed out again.
	s.used_author_ids << account.author_id
}

fn (mut s TestStore) set_password_hash(account_uid string, password_hash string) ! {
	if s.fail {
		return error('store failure')
	}
	mut account := s.accounts[account_uid]
	account.password_hash = password_hash
	s.accounts[account_uid] = account
}

fn (mut s TestStore) create_session(account_uid string, token_hash string) ! {
	if s.fail {
		return error('store failure')
	}
	s.sessions[token_hash] = account_uid
}

fn (s TestStore) account_by_session(token_hash string) !(db.Account, bool) {
	if s.fail {
		return error('store failure')
	}
	uid := s.sessions[token_hash] or { return db.Account{}, false }
	account := s.accounts[uid] or { return db.Account{}, false }
	return account, true
}

fn (mut s TestStore) delete_session(token_hash string) ! {
	if s.fail {
		return error('store failure')
	}
	s.sessions.delete(token_hash)
}

fn get(path string) http.Response {
	mut server := new(new_test_store())
	return server.handle(http.Request{
		method: .get
		url:    path
	})
}

fn get_failing(path string) http.Response {
	mut server := new(TestStore{
		fail: true
	})
	return server.handle(http.Request{
		method: .get
		url:    path
	})
}

fn session_token(resp http.Response) string {
	header := resp.header.get(.set_cookie) or { return '' }
	parts := header.split(';')[0].split('=')
	return if parts.len > 1 { parts[1] } else { '' }
}

fn authed_request(token string, method http.Method, url string, data string) http.Request {
	mut req := http.Request{
		method: method
		url:    url
		data:   data
	}
	if token != '' {
		req.add_cookie(http.Cookie{
			name:  'conam_session'
			value: token
		})
	}
	return req
}

fn numeric_author_id(body string, name string) string {
	marker := '${name} - '
	idx := body.index(marker) or { return '' }
	rest := body[idx + marker.len..]
	if rest.len < 10 {
		return ''
	}
	id := rest[..10]
	if id == '0000000000' {
		return ''
	}
	for ch in id {
		if ch < `0` || ch > `9` {
			return ''
		}
	}
	return id
}

fn test_index_lists_boards() {
	resp := get('/')
	assert resp.status_code == 200
	assert resp.body.contains('/a/')
	assert resp.body.contains('/cal/')
	assert resp.body.contains('Anime &amp; Manga')
}

fn test_index_has_no_sidebar_or_footer() {
	resp := get('/')
	assert resp.status_code == 200
	assert !resp.body.contains('sidebar')
	assert !resp.body.contains('site-footer')
	assert !resp.body.contains('brand-mark')
	assert resp.body.contains('box-header')
	assert resp.body.contains('What is Conam?')
}

fn test_index_shows_no_board_descriptions() {
	resp := get('/')
	assert resp.status_code == 200
	// Descriptions live on the board pages, not the front page.
	assert !resp.body.contains('Donor-exclusive thread creation')
	assert !resp.body.contains('Mafia-related discussions')
	assert !resp.body.contains('Public voice calls and discussions')
	assert resp.body.contains('board-tile')
	// The description is still shown on the board itself.
	board := get('/do/')
	assert board.body.contains('Donor-exclusive thread creation')
}

fn test_rules_page() {
	resp := get('/rules/')
	assert resp.status_code == 200
	assert resp.body.contains('Global Rules')
	assert resp.body.contains('rule-example')
	assert resp.body.contains('ie. commonly 18+')
	assert resp.body.contains('Do not evade bans')
	assert resp.body.contains('Stay on topic')
	assert resp.body.contains('Community Guidelines (Recommended)')
	assert resp.body.contains('recommendations, not enforceable rules')
	assert resp.body.contains('not grounds for a ban')
	assert resp.body.contains('Please avoid spam, flooding and raids')
	css := get('/style.css')
	assert css.body.contains('.rules-list')
	assert css.body.contains('.rule-example')
	assert css.body.contains('.rule-number')
}

fn test_rules_without_trailing_slash_redirects() {
	resp := get('/rules')
	assert resp.status_code == 303
	assert (resp.header.get(.location) or { '' }) == '/rules/'
}

fn test_faq_page() {
	resp := get('/faq/')
	assert resp.status_code == 200
	assert resp.body.contains('Do I need an account')
	assert resp.body.contains('120 active threads')
	assert resp.body.contains('faq-list')
	css := get('/style.css')
	assert css.body.contains('.faq-list')
	assert css.body.contains('.faq-question')
}

fn test_faq_without_trailing_slash_redirects() {
	resp := get('/faq')
	assert resp.status_code == 303
	assert (resp.header.get(.location) or { '' }) == '/faq/'
}

fn test_board_page() {
	resp := get('/a/')
	assert resp.status_code == 200
	assert resp.body.contains('/a/')
	assert resp.body.contains('No threads yet.')
	assert resp.body.contains('feed-empty')
	assert resp.body.contains('Posting as Anonymous')
	assert resp.body.contains('name="body"')
	assert resp.body.contains('All boards')
	css := get('/style.css')
	assert css.body.contains('.composer')
	assert css.body.contains('.thread-card')
	assert css.body.contains('.post-actions')
	assert css.body.contains('.reply')
}

fn test_donor_board_note() {
	resp := get('/do/')
	assert resp.status_code == 200
	assert resp.body.contains('Only Donors can create threads')
}

fn test_board_without_trailing_slash_redirects() {
	resp := get('/v')
	assert resp.status_code == 303
	assert (resp.header.get(.location) or { '' }) == '/v/'
}

fn test_unknown_board_is_not_found() {
	resp := get('/nope/')
	assert resp.status_code == 404
}

fn test_unknown_path_is_not_found() {
	resp := get('/foo/bar')
	assert resp.status_code == 404
}

fn test_stylesheet() {
	resp := get('/style.css')
	assert resp.status_code == 200
	assert resp.body.contains('.board-list')
}

fn test_store_failure_is_an_error_page() {
	resp := get_failing('/')
	assert resp.status_code == 500
	resp_board := get_failing('/a/')
	assert resp_board.status_code == 500
}

fn test_create_thread_then_listed_on_board() {
	mut store := new_test_store()
	mut server := new(store)
	resp := server.handle(http.Request{
		method: .post
		url:    '/a/'
		data:   'subject=Hello+Conam&body=First+post+body'
	})
	assert resp.status_code == 303
	assert (resp.header.get(.location) or { '' }) == '/a/'

	page := server.handle(http.Request{
		method: .get
		url:    '/a/'
	})
	assert page.status_code == 200
	assert page.body.contains('Hello Conam')
	assert page.body.contains('First post body')
	assert page.body.contains('Anonymous - 0000000000')
	assert !page.body.contains('No threads yet.')
}

fn test_create_thread_requires_body() {
	mut store := new_test_store()
	mut server := new(store)
	resp := server.handle(http.Request{
		method: .post
		url:    '/a/'
		data:   'subject=No+body&body=++'
	})
	assert resp.status_code == 400
	assert resp.body.contains('Post text is required.')
}

fn test_create_thread_rejects_subject_over_limit() {
	mut store := new_test_store()
	mut server := new(store)
	resp := server.handle(http.Request{
		method: .post
		url:    '/a/'
		data:   'subject=${'x'.repeat(101)}&body=text'
	})
	assert resp.status_code == 400
	assert resp.body.contains('Subject is too long')
}

fn test_create_thread_on_donor_board_is_forbidden() {
	mut store := new_test_store()
	mut server := new(store)
	resp := server.handle(http.Request{
		method: .post
		url:    '/do/'
		data:   'body=text'
	})
	assert resp.status_code == 403
	assert resp.body.contains('Only Donors can create threads')
}

fn test_create_thread_unknown_board_is_not_found() {
	mut store := new_test_store()
	mut server := new(store)
	resp := server.handle(http.Request{
		method: .post
		url:    '/nope/'
		data:   'body=text'
	})
	assert resp.status_code == 404
}

fn test_thread_body_is_escaped() {
	mut store := new_test_store()
	mut server := new(store)
	server.handle(http.Request{
		method: .post
		url:    '/a/'
		data:   'body=%3Cscript%3Ealert(1)%3C%2Fscript%3E'
	})
	page := server.handle(http.Request{
		method: .get
		url:    '/a/'
	})
	assert page.body.contains('&lt;script&gt;')
	assert !page.body.contains('<script>alert(1)</script>')
}

fn test_reply_flow_and_board_count() {
	mut store := new_test_store()
	mut server := new(store)
	server.handle(http.Request{
		method: .post
		url:    '/a/'
		data:   'subject=Thread+one&body=Opening+post'
	})
	resp := server.handle(http.Request{
		method: .post
		url:    '/a/test-uid-0/'
		data:   'body=A+reply+here'
	})
	assert resp.status_code == 303
	assert (resp.header.get(.location) or { '' }) == '/a/test-uid-0/#post-test-post-0'

	page := server.handle(http.Request{
		method: .get
		url:    '/a/test-uid-0/'
	})
	assert page.status_code == 200
	assert page.body.contains('Opening post')
	assert page.body.contains('A reply here')
	assert page.body.contains('1 reply')
	assert page.body.contains('Back to /a/')
	// Every post shows its own visible >> ref and anchor id.
	assert page.body.contains('id="post-test-uid-0"')
	assert page.body.contains('id="post-test-post-0"')
	assert page.body.contains('&gt;&gt;test-uid')
	assert page.body.contains('&gt;&gt;test-pos')
	// A reply with no explicit target links to the opening post.
	assert page.body.contains('class="reply-to" href="#post-test-uid-0"')

	board := server.handle(http.Request{
		method: .get
		url:    '/a/'
	})
	assert board.body.contains('1 reply')
	assert board.body.contains('View Thread')
	assert board.body.contains('/a/test-uid-0/')
	// Board shows a button to the thread, not inline reply bodies.
	assert !board.body.contains('A reply here')
}

fn test_reply_requires_body() {
	mut store := new_test_store()
	mut server := new(store)
	server.handle(http.Request{
		method: .post
		url:    '/a/'
		data:   'body=Opening+post'
	})
	resp := server.handle(http.Request{
		method: .post
		url:    '/a/test-uid-0/'
		data:   'body='
	})
	assert resp.status_code == 400
	assert resp.body.contains('Reply text is required.')
}

fn test_thread_page_unknown_thread_is_not_found() {
	mut store := new_test_store()
	mut server := new(store)
	resp := server.handle(http.Request{
		method: .get
		url:    '/a/nope/'
	})
	assert resp.status_code == 404
}

fn test_reply_on_wrong_board_is_not_found() {
	mut store := new_test_store()
	mut server := new(store)
	server.handle(http.Request{
		method: .post
		url:    '/a/'
		data:   'body=Opening+post'
	})
	resp := server.handle(http.Request{
		method: .post
		url:    '/b/test-uid-0/'
		data:   'body=wrong+board'
	})
	assert resp.status_code == 404
}

fn test_reply_body_is_escaped() {
	mut store := new_test_store()
	mut server := new(store)
	server.handle(http.Request{
		method: .post
		url:    '/a/'
		data:   'body=Opening+post'
	})
	server.handle(http.Request{
		method: .post
		url:    '/a/test-uid-0/'
		data:   'body=%3Cb%3Ex%3C%2Fb%3E'
	})
	page := server.handle(http.Request{
		method: .get
		url:    '/a/test-uid-0/'
	})
	assert page.body.contains('&lt;b&gt;x&lt;/b&gt;')
	assert !page.body.contains('<b>x</b>')
}

fn test_reply_to_specific_reply() {
	mut store := new_test_store()
	mut server := new(store)
	server.handle(http.Request{
		method: .post
		url:    '/a/'
		data:   'body=Opening+post'
	})
	server.handle(http.Request{
		method: .post
		url:    '/a/test-uid-0/'
		data:   'body=First+reply'
	})
	server.handle(http.Request{
		method: .post
		url:    '/a/test-uid-0/'
		data:   'body=Unrelated+reply'
	})
	resp := server.handle(http.Request{
		method: .post
		url:    '/a/test-uid-0/'
		data:   'body=Targeted+reply&reply_to=test-post-0'
	})
	assert resp.status_code == 303
	assert (resp.header.get(.location) or { '' }) == '/a/test-uid-0/#post-test-post-2'

	page := server.handle(http.Request{
		method: .get
		url:    '/a/test-uid-0/'
	})
	// Every reply shows its own visible >> ref and an anchor id.
	assert page.body.contains('id="post-test-post-0"')
	assert page.body.contains('id="post-test-post-1"')
	assert page.body.contains('id="post-test-post-2"')
	assert page.body.contains('href="#post-test-post-0"')
	assert page.body.contains('href="#post-test-post-2"')
	// The targeted reply links to the post it answered.
	assert page.body.contains('class="reply-to" href="#post-test-post-0"')
	assert page.body.contains('&gt;&gt;test-pos')
	assert page.body.contains('Targeted reply')
	// A reply to a reply nests inside the post it answers.
	assert page.body.contains('class="reply-children"')
	// Nested replies start hidden, even small subtrees.
	assert page.body.contains('<details class="reply-children"><summary>')
	assert page.body.contains('Show replies (1)')
	assert !page.body.contains('<details class="reply-children" open>')
	assert page.body.contains('class="reply reply-depth-1" id="post-test-post-0"')
	assert page.body.contains('class="reply reply-depth-2" id="post-test-post-2"')
	// Reply links are dedicated buttons, on replies and on the opening post.
	assert page.body.contains('class="reply-button"')
	assert page.body.contains('<a class="reply-button" href="#reply-box">Reply</a>')
	first_idx := page.body.index('id="post-test-post-0"') or { -1 }
	children_idx := page.body.index('class="reply-children"') or { -1 }
	targeted_idx := page.body.index('id="post-test-post-2"') or { -1 }
	unrelated_idx := page.body.index('id="post-test-post-1"') or { -1 }
	assert first_idx >= 0 && children_idx > first_idx && targeted_idx > children_idx && unrelated_idx > targeted_idx
	// The composer sits between the opening post and the replies.
	op_idx := page.body.index('id="post-test-uid-0"') or { -1 }
	composer_idx := page.body.index('id="reply-box"') or { -1 }
	assert op_idx >= 0 && composer_idx > op_idx && first_idx > composer_idx
	css := server.handle(http.Request{
		method: .get
		url:    '/style.css'
	})
	assert css.body.contains('.reply-children')
	assert css.body.contains('.collapse-show')
	assert css.body.contains('.reply-button')
	assert css.body.contains('.replies > .reply')

	// The thread page composer preselects the target from the query.
	targeted := server.handle(http.Request{
		method: .get
		url:    '/a/test-uid-0/?reply_to=test-post-0'
	})
	assert targeted.body.contains('Replying to')
	assert targeted.body.contains('name="reply_to" value="test-post-0"')
}

fn test_deep_reply_chain_indent_is_capped() {
	mut store := new_test_store()
	mut server := new(store)
	server.handle(http.Request{
		method: .post
		url:    '/a/'
		data:   'body=Opening+post'
	})
	server.handle(http.Request{
		method: .post
		url:    '/a/test-uid-0/'
		data:   'body=Chain+one'
	})
	server.handle(http.Request{
		method: .post
		url:    '/a/test-uid-0/'
		data:   'body=Chain+two&reply_to=test-post-0'
	})
	server.handle(http.Request{
		method: .post
		url:    '/a/test-uid-0/'
		data:   'body=Chain+three&reply_to=test-post-1'
	})
	server.handle(http.Request{
		method: .post
		url:    '/a/test-uid-0/'
		data:   'body=Chain+four&reply_to=test-post-2'
	})
	server.handle(http.Request{
		method: .post
		url:    '/a/test-uid-0/'
		data:   'body=Chain+five&reply_to=test-post-3'
	})

	page := server.handle(http.Request{
		method: .get
		url:    '/a/test-uid-0/'
	})
	// Nesting depth is capped instead of pushing deep chains off screen.
	assert page.body.contains('class="reply reply-depth-4" id="post-test-post-4"')
	assert !page.body.contains('reply-depth-5')
	// Replies below depth 4 start collapsed with a show toggle.
	assert page.body.contains('<details class="reply-children"><summary>')
	assert page.body.contains('Show replies (1)')
	assert page.body.contains('class="reply-button" href="/a/test-uid-0/?reply_to=test-post-4#reply-box"')
	css := server.handle(http.Request{
		method: .get
		url:    '/style.css'
	})
	assert css.body.contains('.reply-depth-3 > .reply-children')
	assert !css.body.contains('.reply-depth-4 > .reply-children')
	assert css.body.contains('margin-left: 0;')
}

fn test_massive_reply_subtree_collapsed_by_default() {
	mut store := new_test_store()
	mut server := new(store)
	server.handle(http.Request{
		method: .post
		url:    '/a/'
		data:   'body=Opening+post'
	})
	server.handle(http.Request{
		method: .post
		url:    '/a/test-uid-0/'
		data:   'body=Parent+reply'
	})
	for i in 1 .. 6 {
		server.handle(http.Request{
			method: .post
			url:    '/a/test-uid-0/'
			data:   'body=Child+${i}&reply_to=test-post-0'
		})
	}

	page := server.handle(http.Request{
		method: .get
		url:    '/a/test-uid-0/'
	})
	// Five nested answers collapse by default with a counted toggle.
	assert page.body.contains('<details class="reply-children"><summary>')
	assert page.body.contains('Show replies (5)')
	assert !page.body.contains('<details class="reply-children" open>')
	// The nested replies are still present in the page.
	assert page.body.contains('id="post-test-post-5"')
}

fn test_reply_to_unknown_target_is_rejected() {
	mut store := new_test_store()
	mut server := new(store)
	server.handle(http.Request{
		method: .post
		url:    '/a/'
		data:   'body=Opening+post'
	})
	resp := server.handle(http.Request{
		method: .post
		url:    '/a/test-uid-0/'
		data:   'body=text&reply_to=nope'
	})
	assert resp.status_code == 400
	assert resp.body.contains('That reply no longer exists.')
}

fn test_non_get_is_rejected() {
	mut server := new(new_test_store())
	resp := server.handle(http.Request{
		method: .put
		url:    '/'
	})
	assert resp.status_code == 405
}

fn test_escape_html() {
	assert escape_html('<script>alert("x")</script>') == '&lt;script&gt;alert(&quot;x&quot;)&lt;/script&gt;'
	assert escape_html('a & b') == 'a &amp; b'
	assert escape_html("it's") == 'it&#39;s'
}

fn test_index_account_bar_for_anonymous() {
	resp := get('/')
	assert resp.status_code == 200
	assert resp.body.contains('id="account"')
	assert resp.body.contains('href="/login/"')
	assert resp.body.contains('href="/register/"')
	// Login and registration live on their own pages, not the front page.
	assert !resp.body.contains('action="/account/login/"')
	assert !resp.body.contains('action="/account/register/"')
}

fn test_login_and_register_pages() {
	login := get('/login/')
	assert login.status_code == 200
	assert login.body.contains('action="/account/login/"')

	register := get('/register/')
	assert register.status_code == 200
	assert register.body.contains('action="/account/register/"')

	redirect_resp := get('/login')
	assert redirect_resp.status_code == 303
	assert (redirect_resp.header.get(.location) or { '' }) == '/login/'

	mut store := new_test_store()
	mut server := new(store)
	bad_login := server.handle(http.Request{
		method: .post
		url:    '/account/login/'
		data:   'login=nobody&password=password123'
	})
	assert bad_login.status_code == 401
	assert bad_login.body.contains('action="/account/login/"')
}

fn test_account_register_alias_and_posting_identity() {
	mut store := new_test_store()
	mut server := new(store)
	resp := server.handle(http.Request{
		method: .post
		url:    '/account/register/'
		data:   'alias=alice&password=password123&confirm=password123'
	})
	assert resp.status_code == 303
	token := session_token(resp)
	assert token != ''

	home := server.handle(authed_request(token, .get, '/', ''))
	assert home.body.contains('href="/account/"')
	assert home.body.contains('Posting as alice - ')

	board := server.handle(authed_request(token, .get, '/a/', ''))
	assert board.body.contains('Posting as alice - ')

	server.handle(authed_request(token, .post, '/a/', 'body=Account+thread'))
	server.handle(authed_request(token, .post, '/a/test-uid-0/', 'body=Account+reply'))
	thread_resp := server.handle(authed_request(token, .get, '/a/test-uid-0/', ''))
	assert thread_resp.body.contains('Account thread')
	assert thread_resp.body.contains('Account reply')
	assert numeric_author_id(thread_resp.body, 'alice') != ''

	rerenamed_resp := server.handle(authed_request(token, .post, '/account/alias/', 'alias=alice2'))
	assert rerenamed_resp.status_code == 303
	home2 := server.handle(authed_request(token, .get, '/', ''))
	assert home2.body.contains('Posting as alice2 - ')

	server.handle(authed_request(token, .post, '/a/test-uid-0/', 'body=Second+alias+reply'))
	thread_resp2 := server.handle(authed_request(token, .get, '/a/test-uid-0/', ''))
	assert numeric_author_id(thread_resp2.body, 'alice2') != ''

	logout := server.handle(authed_request(token, .post, '/account/logout/', ''))
	assert logout.status_code == 303
	anon := server.handle(authed_request(token, .get, '/', ''))
	assert anon.body.contains('Posting as Anonymous - 0000000000')

	login := server.handle(http.Request{
		method: .post
		url:    '/account/login/'
		data:   'login=alice2&password=password123'
	})
	assert login.status_code == 303
	token2 := session_token(login)
	assert token2 != '' && token2 != token
	home3 := server.handle(authed_request(token2, .get, '/', ''))
	assert home3.body.contains('Posting as alice2 - ')
}

fn test_account_register_without_alias_posts_as_anonymous() {
	mut store := new_test_store()
	mut server := new(store)
	resp := server.handle(http.Request{
		method: .post
		url:    '/account/register/'
		data:   'password=password123&confirm=password123'
	})
	assert resp.status_code == 303
	token := session_token(resp)
	assert token != ''
	home := server.handle(authed_request(token, .get, '/', ''))
	assert home.body.contains('Posting as Anonymous - ')
	author_id := numeric_author_id(home.body, 'Posting as Anonymous')
	assert author_id != ''

	server.handle(authed_request(token, .post, '/account/logout/', ''))
	login := server.handle(http.Request{
		method: .post
		url:    '/account/login/'
		data:   'login=${author_id}&password=password123'
	})
	assert login.status_code == 303
}

fn test_account_settings_page_and_password_change() {
	mut store := new_test_store()
	mut server := new(store)
	server.handle(http.Request{
		method: .post
		url:    '/account/register/'
		data:   'alias=alice&password=password123&confirm=password123'
	})
	login_resp := server.handle(http.Request{
		method: .post
		url:    '/account/login/'
		data:   'login=alice&password=password123'
	})
	token := session_token(login_resp)
	assert token != ''

	anon_settings := server.handle(http.Request{
		method: .get
		url:    '/account/'
	})
	assert anon_settings.status_code == 303

	settings := server.handle(authed_request(token, .get, '/account/', ''))
	assert settings.status_code == 200
	// Account, password and delete each get their own box.
	assert settings.body.split('<section class="box account-card">').len == 4
	assert settings.body.contains('action="/account/alias/"')
	assert settings.body.contains('action="/account/password/"')
	assert settings.body.contains('action="/account/logout/"')

	wrong := server.handle(authed_request(token, .post, '/account/password/',
		'current_password=nope&new_password=newpassword456&confirm=newpassword456'))
	assert wrong.status_code == 401

	changed := server.handle(authed_request(token, .post, '/account/password/',
		'current_password=password123&new_password=newpassword456&confirm=newpassword456'))
	assert changed.status_code == 303

	server.handle(authed_request(token, .post, '/account/logout/', ''))
	old_login := server.handle(http.Request{
		method: .post
		url:    '/account/login/'
		data:   'login=alice&password=password123'
	})
	assert old_login.status_code == 401
	new_login := server.handle(http.Request{
		method: .post
		url:    '/account/login/'
		data:   'login=alice&password=newpassword456'
	})
	assert new_login.status_code == 303
}

fn test_account_reset_alias_and_deletion() {
	mut store := new_test_store()
	mut server := new(store)
	resp := server.handle(http.Request{
		method: .post
		url:    '/account/register/'
		data:   'alias=alice&password=password123&confirm=password123'
	})
	token := session_token(resp)
	assert token != ''

	settings := server.handle(authed_request(token, .get, '/account/', ''))
	assert settings.body.contains('action="/account/reset-alias/"')
	assert settings.body.contains('action="/account/delete/"')

	reset := server.handle(authed_request(token, .post, '/account/reset-alias/', ''))
	assert reset.status_code == 303
	home := server.handle(authed_request(token, .get, '/', ''))
	old_author_id := numeric_author_id(home.body, 'Posting as Anonymous')
	assert old_author_id != ''

	wrong := server.handle(authed_request(token, .post, '/account/delete/', 'password=nope-nope'))
	assert wrong.status_code == 401

	deleted := server.handle(authed_request(token, .post, '/account/delete/', 'password=password123'))
	assert deleted.status_code == 303

	anon := server.handle(authed_request(token, .get, '/', ''))
	assert anon.body.contains('Posting as Anonymous - 0000000000')

	old_login := server.handle(http.Request{
		method: .post
		url:    '/account/login/'
		data:   'login=${old_author_id}&password=password123'
	})
	assert old_login.status_code == 401

	// The alias can be registered again, but the old numeric id is retired.
	re_resp := server.handle(http.Request{
		method: .post
		url:    '/account/register/'
		data:   'alias=alice&password=password123&confirm=password123'
	})
	assert re_resp.status_code == 303
	token2 := session_token(re_resp)
	home2 := server.handle(authed_request(token2, .get, '/', ''))
	new_author_id := numeric_author_id(home2.body, 'Posting as alice')
	assert new_author_id != '' && new_author_id != old_author_id
}

fn test_account_duplicate_and_wrong_password_rejected() {
	mut store := new_test_store()
	mut server := new(store)
	server.handle(http.Request{
		method: .post
		url:    '/account/register/'
		data:   'alias=alice&password=password123&confirm=password123'
	})
	dup := server.handle(http.Request{
		method: .post
		url:    '/account/register/'
		data:   'alias=alice&password=password123&confirm=password123'
	})
	// Duplicate aliases are allowed across accounts.
	assert dup.status_code == 303
	assert session_token(dup) != ''

	bad := server.handle(http.Request{
		method: .post
		url:    '/account/login/'
		data:   'login=alice&password=wrong-password'
	})
	assert bad.status_code == 401
}

fn test_account_validation() {
	mut store := new_test_store()
	mut server := new(store)
	short := server.handle(http.Request{
		method: .post
		url:    '/account/register/'
		data:   'alias=alice&password=short&confirm=short'
	})
	assert short.status_code == 400

	reserved := server.handle(http.Request{
		method: .post
		url:    '/account/register/'
		data:   'alias=Anonymous&password=password123&confirm=password123'
	})
	assert reserved.status_code == 400

	server.handle(http.Request{
		method: .post
		url:    '/account/register/'
		data:   'alias=alice&password=password123&confirm=password123'
	})
	token_resp := server.handle(http.Request{
		method: .post
		url:    '/account/login/'
		data:   'login=alice&password=password123'
	})
	token := session_token(token_resp)
	assert token != ''
	invalid := server.handle(authed_request(token, .post, '/account/alias/', 'alias=ab'))
	assert invalid.status_code == 400
}

fn test_render_index_escapes_board_names() {
	content := render_index([
		boards.Board{
			slug:        'x'
			name:        '<b>bad</b>'
			description: 'd'
		},
	], db.Account{}, false, '')
	assert content.contains('&lt;b&gt;bad&lt;/b&gt;')
	assert !content.contains('<b>bad</b>')
}
