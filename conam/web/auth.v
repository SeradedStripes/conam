module web

import crypto.bcrypt
import crypto.rand
import crypto.sha256
import db
import net.http

const session_cookie_name = 'conam_session'
const session_max_age_seconds = 2592000

fn (mut s Server) current_account(req http.Request) !(db.Account, bool) {
	cookie := req.cookie(session_cookie_name) or { return db.Account{}, false }
	if cookie.value.trim_space() == '' {
		return db.Account{}, false
	}
	return s.store.account_by_session(hash_session_token(cookie.value))
}

// posting_identity returns the name and id new posts are sent as.
// Accounts without an alias post as Anonymous with their numeric id.
fn posting_identity(account db.Account, logged_in bool) (string, string) {
	if !logged_in {
		return db.anonymous_author_name, db.anonymous_author_id
	}
	name := if account.current_alias != '' {
		account.current_alias
	} else {
		db.anonymous_author_name
	}
	return name, account.author_id
}

fn hash_password(password string) !string {
	return bcrypt.generate_from_password(password.bytes(), bcrypt.default_cost)
}

fn verify_password(password string, stored_hash string) bool {
	bcrypt.compare_hash_and_password(password.bytes(), stored_hash.bytes()) or { return false }
	return true
}

fn new_session_token() !string {
	bytes := rand.bytes(32)!
	return bytes.hex()
}

fn hash_session_token(token string) string {
	return sha256.sum256(token.bytes()).hex()
}

fn (mut s Server) start_session(account_uid string) !string {
	token := new_session_token()!
	s.store.create_session(account_uid, hash_session_token(token))!
	return token
}

fn session_cookie_value(token string) string {
	return '${session_cookie_name}=${token}; Path=/; HttpOnly; SameSite=Lax; Max-Age=${session_max_age_seconds}'
}

fn clear_session_cookie_value() string {
	return '${session_cookie_name}=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0'
}

fn redirect_with_cookie(location string, cookie_value string) http.Response {
	mut resp := redirect(location)
	resp.header.add(.set_cookie, cookie_value)
	return resp
}

fn valid_alias(alias string) bool {
	if alias.runes().len < 3 || alias.runes().len > 24 {
		return false
	}
	if alias.to_lower() == 'anonymous' {
		return false
	}
	for ch in alias.runes() {
		is_letter := (ch >= `a` && ch <= `z`) || (ch >= `A` && ch <= `Z`)
		is_digit := ch >= `0` && ch <= `9`
		if !is_letter && !is_digit && ch != `_` && ch != `-` {
			return false
		}
	}
	return true
}

fn (mut s Server) register_account(req http.Request) http.Response {
	form := http.parse_form(req.data)
	mut alias := (form['alias'] or { '' }).trim_space()
	password := form['password'] or { '' }
	confirm := form['confirm'] or { '' }
	mut message := ''
	if alias != '' && !valid_alias(alias) {
		message = 'Aliases need 3 to 24 letters, numbers, underscores or hyphens.'
	} else if password.bytes().len < 8 || password.bytes().len > 72 {
		message = 'Passwords need 8 to 72 characters.'
	} else if password != confirm {
		message = 'Passwords do not match.'
	}
	if message != '' {
		return s.register_page(.bad_request, message)
	}
	password_hash := hash_password(password) or { return internal_error() }
	account := s.store.create_account(password_hash, alias) or { return internal_error() }
	token := s.start_session(account.uid) or { return internal_error() }
	return redirect_with_cookie('/#account', session_cookie_value(token))
}

fn (mut s Server) login_account(req http.Request) http.Response {
	form := http.parse_form(req.data)
	login := (form['login'] or { '' }).trim_space()
	password := form['password'] or { '' }
	account, found := s.store.account_by_login(login) or { return internal_error() }
	if !found || !verify_password(password, account.password_hash) {
		return s.login_page(.unauthorized, 'Invalid login or password.')
	}
	token := s.start_session(account.uid) or { return internal_error() }
	return redirect_with_cookie('/#account', session_cookie_value(token))
}

fn (mut s Server) logout_account(req http.Request) http.Response {
	if cookie := req.cookie(session_cookie_name) {
		s.store.delete_session(hash_session_token(cookie.value)) or { return internal_error() }
	}
	return redirect_with_cookie('/#account', clear_session_cookie_value())
}

// account_settings renders the settings page, or sends anonymous
// visitors to the login page first.
fn (mut s Server) account_settings(req http.Request) http.Response {
	account, logged_in := s.current_account(req) or { return internal_error() }
	if !logged_in {
		return redirect('/login/')
	}
	posting_name, posting_id := posting_identity(account, true)
	return html_response(.ok, render_settings(posting_name, posting_id, account.current_alias, ''))
}

fn (mut s Server) rename_account_alias(req http.Request) http.Response {
	account, logged_in := s.current_account(req) or { return internal_error() }
	if !logged_in {
		return redirect('/login/')
	}
	form := http.parse_form(req.data)
	alias := (form['alias'] or { '' }).trim_space()
	if alias != '' && !valid_alias(alias) {
		return s.settings_error(account,
			.bad_request, 'Aliases need 3 to 24 letters, numbers, underscores or hyphens.')
	}
	s.store.rename_alias(account.uid, alias) or { return internal_error() }
	return redirect('/account/')
}

fn (mut s Server) change_account_password(req http.Request) http.Response {
	account, logged_in := s.current_account(req) or { return internal_error() }
	if !logged_in {
		return redirect('/login/')
	}
	form := http.parse_form(req.data)
	current_password := form['current_password'] or { '' }
	new_password := form['new_password'] or { '' }
	confirm := form['confirm'] or { '' }
	if !verify_password(current_password, account.password_hash) {
		return s.settings_error(account, .unauthorized, 'Current password is incorrect.')
	}
	if new_password.bytes().len < 8 || new_password.bytes().len > 72 {
		return s.settings_error(account, .bad_request, 'Passwords need 8 to 72 characters.')
	}
	if new_password != confirm {
		return s.settings_error(account, .bad_request, 'Passwords do not match.')
	}
	password_hash := hash_password(new_password) or { return internal_error() }
	s.store.set_password_hash(account.uid, password_hash) or { return internal_error() }
	return redirect('/account/')
}

fn (mut s Server) reset_account_alias(req http.Request) http.Response {
	account, logged_in := s.current_account(req) or { return internal_error() }
	if !logged_in {
		return redirect('/login/')
	}
	s.store.rename_alias(account.uid, '') or { return internal_error() }
	return redirect('/account/')
}

fn (mut s Server) delete_account(req http.Request) http.Response {
	account, logged_in := s.current_account(req) or { return internal_error() }
	if !logged_in {
		return redirect('/login/')
	}
	form := http.parse_form(req.data)
	password := form['password'] or { '' }
	if !verify_password(password, account.password_hash) {
		return s.settings_error(account, .unauthorized, 'Current password is incorrect.')
	}
	s.store.delete_account(account.uid) or { return internal_error() }
	return redirect_with_cookie('/#account', clear_session_cookie_value())
}

fn (mut s Server) login_page(status http.Status, error_message string) http.Response {
	return html_response(status, render_login(error_message))
}

fn (mut s Server) register_page(status http.Status, error_message string) http.Response {
	return html_response(status, render_register(error_message))
}

fn (mut s Server) settings_error(account db.Account, status http.Status, message string) http.Response {
	posting_name, posting_id := posting_identity(account, true)
	return html_response(status, render_settings(posting_name, posting_id, account.current_alias, message))
}
