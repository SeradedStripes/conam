module web

import db
import net.http
import time

pub const version = '0.0.1'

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
	started := time.now().unix_nano()
	path := req.url.all_before('?')
	return finish_response(s.route(req, path), started)
}

// finish_response stamps the server-side load time into the footer.
// new_response sets Content-Length from the unstamped body, so refresh it.
fn finish_response(resp http.Response, started i64) http.Response {
	mut stamped := resp
	stamped.body = stamped.body.replace('{{load_time}}', format_load_time(time.now().unix_nano() - started))
	stamped.header.set(.content_length, stamped.body.len.str())
	return stamped
}

fn (mut s Server) route(req http.Request, path string) http.Response {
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
		else {
			trimmed := path.trim('/')
			slug := trimmed.all_before('/')
			if slug == '' || trimmed != slug {
				return not_found()
			}
			board, found := s.store.board_by_slug(slug) or { return internal_error() }
			if !found {
				return not_found()
			}
			if path == '/${slug}' {
				return redirect('/${slug}/')
			}
			return html_response(.ok, render_board(board))
		}
	}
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
