module web

import boards
import db
import net.http
import net.urllib

pub struct Server {
mut:
	store db.Store
}

pub fn new(store db.Store) Server {
	return Server{
		store: store
	}
}

pub fn run(addr string, store db.Store) {
	mut handler := new(store)
	mut server := http.Server{}
	server.addr = addr
	server.handler = handler
	server.listen_and_serve()
}

pub fn (mut s Server) handle(req http.Request) http.Response {
	path := req.url.all_before('?')
	return s.route(req, path)
}

const max_subject_length = 100
const max_body_length = 4000

fn (mut s Server) route(req http.Request, path string) http.Response {
	if req.method == .post {
		parts := path_parts(path)
		if parts.len == 2 && parts[0] == 'account' {
			match parts[1] {
				'register' { return s.register_account(req) }
				'login' { return s.login_account(req) }
				'logout' { return s.logout_account(req) }
				'alias' { return s.rename_account_alias(req) }
				'reset-alias' { return s.reset_account_alias(req) }
				'password' { return s.change_account_password(req) }
				'delete' { return s.delete_account(req) }
				else { return not_found() }
			}
		}
		if parts.len == 1 {
			return s.create_thread(req, parts[0])
		}
		if parts.len == 2 {
			return s.create_reply(req, parts[0], parts[1])
		}
		return not_found()
	}
	if req.method != .get {
		return text_response(.method_not_allowed, 'method not allowed')
	}
	match path {
		'/' {
			return s.index_page(req, .ok, '')
		}
		'/style.css' {
			return stylesheet_response()
		}
		'/rules' {
			return redirect('/rules/')
		}
		'/rules/' {
			return html_response(.ok, render_rules())
		}
		'/faq' {
			return redirect('/faq/')
		}
		'/faq/' {
			return html_response(.ok, render_faq())
		}
		'/login' {
			return redirect('/login/')
		}
		'/login/' {
			return s.login_page(.ok, '')
		}
		'/register' {
			return redirect('/register/')
		}
		'/register/' {
			return s.register_page(.ok, '')
		}
		'/account' {
			return redirect('/account/')
		}
		'/account/' {
			return s.account_settings(req)
		}
		else {
			parts := path_parts(path)
			if parts.len == 0 || parts.len > 2 {
				return not_found()
			}
			slug := parts[0]
			board, found := s.store.board_by_slug(slug) or { return internal_error() }
			if !found {
				return not_found()
			}
			if parts.len == 1 {
				if path == '/${slug}' {
					return redirect('/${slug}/')
				}
				return s.board_page(req, board, .ok, '', '', '')
			}
			thread_uid := parts[1]
			op, thread_found := s.store.thread_by_uid(thread_uid) or { return internal_error() }
			if !thread_found || op.board_slug != slug {
				return not_found()
			}
			if path == '/${slug}/${thread_uid}' {
				return redirect('/${slug}/${thread_uid}/${query_suffix(req)}')
			}
			return s.thread_page(req, board, op, .ok, '', '', query_param(req, 'reply_to'))
		}
	}
}

// path_parts splits `/a/<uid>/` into `['a', '<uid>']`.
fn path_parts(path string) []string {
	trimmed := path.trim('/')
	if trimmed == '' {
		return []
	}
	return trimmed.split('/')
}

fn (mut s Server) thread_page(req http.Request, board boards.Board, op db.Thread, status http.Status, error_message string, draft_body string, reply_to_raw string) http.Response {
	replies := s.store.replies(op.uid) or { return internal_error() }
	target := resolve_reply_target(op, replies, reply_to_raw)
	account, logged_in := s.current_account(req) or { return internal_error() }
	posting_name, posting_id := posting_identity(account, logged_in)
	return html_response(status,
		render_thread(board, op, replies, error_message, draft_body, target, posting_name, posting_id))
}

fn (mut s Server) board_page(req http.Request, board boards.Board, status http.Status, error_message string, subject string, body string) http.Response {
	threads := s.store.threads(board.slug) or { return internal_error() }
	account, logged_in := s.current_account(req) or { return internal_error() }
	posting_name, posting_id := posting_identity(account, logged_in)
	return html_response(status, render_board(board, threads, error_message, subject, body, posting_name, posting_id))
}

fn query_string(req http.Request) string {
	idx := req.url.index('?') or { return '' }
	return req.url[idx + 1..]
}

fn query_param(req http.Request, name string) string {
	query := query_string(req)
	if query == '' {
		return ''
	}
	mut values := urllib.parse_query(query) or { return '' }
	return values.get(name) or { '' }
}

fn query_suffix(req http.Request) string {
	query := query_string(req)
	return if query == '' { '' } else { '?${query}' }
}

// resolve_reply_target normalizes a reply target against a thread's replies.
// The thread uid and unknown uids both resolve to the opening post ('').
fn resolve_reply_target(item db.Thread, replies []db.Post, raw string) string {
	if raw == '' || raw == item.uid {
		return ''
	}
	for reply in replies {
		if reply.uid == raw {
			return raw
		}
	}
	return ''
}

fn (mut s Server) create_reply(req http.Request, slug string, thread_uid string) http.Response {
	board, found := s.store.board_by_slug(slug) or { return internal_error() }
	if !found {
		return not_found()
	}
	op, thread_found := s.store.thread_by_uid(thread_uid) or { return internal_error() }
	if !thread_found || op.board_slug != slug {
		return not_found()
	}
	form := http.parse_form(req.data)
	body := (form['body'] or { '' }).trim_space()
	raw_target := (form['reply_to'] or { '' }).trim_space()
	replies := s.store.replies(thread_uid) or { return internal_error() }
	target := resolve_reply_target(op, replies, raw_target)
	mut message := ''
	if raw_target != '' && raw_target != thread_uid && target == '' {
		message = 'That reply no longer exists.'
	} else if body == '' {
		message = 'Reply text is required.'
	} else if body.runes().len > max_body_length {
		message = 'Reply text is too long (max ${max_body_length} characters).'
	}
	if message != '' {
		return s.thread_page(req, board, op, .bad_request, message, body, raw_target)
	}
	account, logged_in := s.current_account(req) or { return internal_error() }
	posting_name, posting_id := posting_identity(account, logged_in)
	created := s.store.create_reply(thread_uid, target, body, posting_name, posting_id) or {
		return internal_error()
	}
	return redirect('/${slug}/${thread_uid}/#post-${created.uid}')
}

fn (mut s Server) create_thread(req http.Request, slug string) http.Response {
	board, found := s.store.board_by_slug(slug) or { return internal_error() }
	if !found {
		return not_found()
	}
	form := http.parse_form(req.data)
	subject := (form['subject'] or { '' }).trim_space()
	body := (form['body'] or { '' }).trim_space()
	if board.donor_only_threads {
		return s.board_page(req, board, .forbidden, 'Only Donors can create threads on this board.', subject, body)
	}
	mut message := ''
	if body == '' {
		message = 'Post text is required.'
	} else if subject.runes().len > max_subject_length {
		message = 'Subject is too long (max ${max_subject_length} characters).'
	} else if body.runes().len > max_body_length {
		message = 'Post text is too long (max ${max_body_length} characters).'
	}
	if message != '' {
		return s.board_page(req, board, .bad_request, message, subject, body)
	}
	account, logged_in := s.current_account(req) or { return internal_error() }
	posting_name, posting_id := posting_identity(account, logged_in)
	s.store.create_thread(board.slug, subject, body, posting_name, posting_id) or {
		return internal_error()
	}
	return redirect('/${slug}/')
}

fn (mut s Server) index_page(req http.Request, status http.Status, error_message string) http.Response {
	list := s.store.boards() or { return internal_error() }
	account, logged_in := s.current_account(req) or { return internal_error() }
	return html_response(status, render_index(list, account, logged_in, error_message))
}

fn stylesheet_response() http.Response {
	mut resp := http.new_response(status: .ok, body: stylesheet)
	resp.header.add(.content_type, 'text/css; charset=utf-8')
	resp.header.add(.cache_control, 'no-store')
	resp.header.add(.x_content_type_options, 'nosniff')
	return resp
}

fn html_response(status http.Status, body string) http.Response {
	mut resp := http.new_response(status: status, body: body)
	resp.header.add(.content_type, 'text/html; charset=utf-8')
	resp.header.add(.cache_control, 'no-store')
	resp.header.add(.x_content_type_options, 'nosniff')
	return resp
}

fn text_response(status http.Status, body string) http.Response {
	mut resp := http.new_response(status: status, body: body + '\n')
	resp.header.add(.content_type, 'text/plain; charset=utf-8')
	return resp
}

fn redirect(location string) http.Response {
	mut resp := http.new_response(status: .see_other)
	resp.header.add(.location, location)
	return resp
}

fn not_found() http.Response {
	return html_response(.not_found, render_not_found())
}

fn internal_error() http.Response {
	return html_response(.internal_server_error, render_error())
}
