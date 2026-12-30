module web

import boards
import db
import net.http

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
		return s.create_thread_route(req, path)
	}
	if req.method != .get {
		return text_response(.method_not_allowed, 'method not allowed')
	}
	match path {
		'/' {
			return s.index()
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
		else {
			slug, valid := slug_from_path(path)
			if !valid {
				return not_found()
			}
			board, found := s.store.board_by_slug(slug) or { return internal_error() }
			if !found {
				return not_found()
			}
			if path == '/${slug}' {
				return redirect('/${slug}/')
			}
			return s.board_page(board, .ok, '', '', '')
		}
	}
}

// slug_from_path extracts a single path segment such as `a` from `/a/`.
fn slug_from_path(path string) (string, bool) {
	trimmed := path.trim('/')
	slug := trimmed.all_before('/')
	if slug == '' || trimmed != slug {
		return '', false
	}
	return slug, true
}

fn (mut s Server) board_page(board boards.Board, status http.Status, error_message string, subject string, body string) http.Response {
	threads := s.store.threads(board.slug) or { return internal_error() }
	return html_response(status, render_board(board, threads, error_message, subject, body))
}

fn (mut s Server) create_thread_route(req http.Request, path string) http.Response {
	slug, valid := slug_from_path(path)
	if !valid {
		return not_found()
	}
	board, found := s.store.board_by_slug(slug) or { return internal_error() }
	if !found {
		return not_found()
	}
	form := http.parse_form(req.data)
	subject := (form['subject'] or { '' }).trim_space()
	body := (form['body'] or { '' }).trim_space()
	if board.donor_only_threads {
		return s.board_page(board, .forbidden, 'Only Donors can create threads on this board.', subject, body)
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
		return s.board_page(board, .bad_request, message, subject, body)
	}
	s.store.create_thread(board.slug, subject, body) or { return internal_error() }
	return redirect('/${slug}/')
}

fn (mut s Server) index() http.Response {
	list := s.store.boards() or { return internal_error() }
	return html_response(.ok, render_index(list))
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
