module web

import boards
import db
import net.http

struct TestStore {
mut:
	fail    bool
	threads map[string][]db.Thread
}

fn new_test_store() TestStore {
	return TestStore{
		threads: map[string][]db.Thread{}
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
		list << stored[i]
	}
	return list
}

fn (mut s TestStore) create_thread(board_slug string, subject string, body string) !db.Thread {
	if s.fail {
		return error('store failure')
	}
	created := db.Thread{
		uid:              'test-uid-${s.threads[board_slug].len}'
		board_slug:       board_slug
		subject:          subject
		body:             body
		author_name:      db.anonymous_author_name
		author_id:        db.anonymous_author_id
		created_at:       '2026-12-31 12:00'
		last_activity_at: '2026-12-31 12:00'
	}
	mut stored := s.threads[board_slug] or { []db.Thread{} }
	stored << created
	s.threads[board_slug] = stored
	return created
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

fn test_render_index_escapes_board_names() {
	content := render_index([boards.Board{
		slug:        'x'
		name:        '<b>bad</b>'
		description: 'd'
	}])
	assert content.contains('&lt;b&gt;bad&lt;/b&gt;')
	assert !content.contains('<b>bad</b>')
}
