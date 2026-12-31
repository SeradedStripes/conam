module web

import boards
import db

const layout_template = $embed_file('html/layout.html').to_string()
const index_template = $embed_file('html/boards/index.html').to_string()
const board_template = $embed_file('html/boards/board.html').to_string()
const thread_template = $embed_file('html/boards/thread.html').to_string()
const reply_template = $embed_file('html/boards/reply.html').to_string()
const rules_template = $embed_file('html/boards/rules.html').to_string()
const faq_template = $embed_file('html/boards/faq.html').to_string()
const not_found_template = $embed_file('html/errors/not_found.html').to_string()
const error_template = $embed_file('html/errors/error.html').to_string()
const login_template = $embed_file('html/boards/login.html').to_string()
const register_template = $embed_file('html/boards/register.html').to_string()
const settings_template = $embed_file('html/boards/settings.html').to_string()
const stylesheet = $embed_file('css/style.css').to_string()

fn render(template string, values map[string]string) string {
	mut output := template
	for key, value in values {
		output = output.replace('{{${key}}}', escape_html(value))
	}
	return output
}

// render_section repeats a template block once per item.
// Item values are escaped like normal placeholders.
fn render_section(template string, section string, items []map[string]string) string {
	open := '{{#' + section + '}}'
	close := '{{/' + section + '}}'
	start := template.index(open) or { return template }
	end := template.index(close) or { return template }
	if end < start {
		return template
	}
	block := template[start + open.len..end]
	mut rows := ''
	for item in items {
		rows += render(block, item)
	}
	return template[..start] + rows + template[end + close.len..]
}

fn render_layout(title string, content string) string {
	return layout_template.replace('{{title}}', escape_html(title)).replace('{{content}}', content)
}

fn render_index(list []boards.Board, account db.Account, logged_in bool, error_message string) string {
	mut content := render_section(index_template, 'boards', board_rows(list))
	content = render(content, {
		'empty_boards': if list.len == 0 { 'No boards yet.' } else { '' }
	})
	content = content.replace('{{account_html}}', account_html(account, logged_in, error_message))
	return render_layout('Boards', content)
}

fn account_html(account db.Account, logged_in bool, error_message string) string {
	posting_name, posting_id := posting_identity(account, logged_in)
	initial := if logged_in && account.current_alias.len > 0 {
		account.current_alias[..1].to_upper()
	} else {
		'?'
	}
	role := if logged_in { 'User' } else { 'Anonymous' }
	mut out := '<section class="box account-box" id="account"><h2 class="box-header">Account</h2><div class="box-body">'
	if error_message != '' {
		out += '<p class="account-error">${escape_html(error_message)}</p>'
	}
	out += '<div class="account-status"><div class="avatar account-avatar" aria-hidden="true">${escape_html(initial)}</div><div class="account-details">'
	out += '<p><strong>Posting as ${escape_html(posting_name)} - ${escape_html(posting_id)}</strong></p>'
	out += '<p>Roles: ${role}</p>'
	out += '</div>'
	if logged_in {
		out += '<div class="account-actions"><a class="account-button" href="/account/">Account settings</a></div>'
	} else {
		out += '<div class="account-actions"><a class="account-button" href="/login/">Log in</a><a class="account-button" href="/register/">Register</a></div>'
	}
	out += '</div></div></section>'
	return out
}

fn render_board(board boards.Board, threads []db.Thread, error_message string, subject string, body string, posting_name string, posting_id string) string {
	note := if board.donor_only_threads {
		'Only Donors can create threads on this board. Anyone can participate in existing threads.'
	} else {
		''
	}
	description := if board.description != board.name { board.description } else { '' }
	mut content := render(board_template, {
		'board_slug':        board.slug
		'board_label':       board.label()
		'board_name':        board.name
		'board_description': description
		'board_note':        note
		'draft_error':       error_message
		'draft_subject':     subject
		'draft_body':        body
		'posting_name':      posting_name
		'posting_id':        posting_id
	})
	content = render_section(content, 'threads', thread_rows(threads))
	empty_state := if threads.len == 0 {
		'<div class="feed-empty"><h3>No threads yet.</h3><p>Be the first to start a discussion on ${escape_html(board.label())}.</p></div>'
	} else {
		''
	}
	content = content.replace('{{empty_state}}', empty_state)
	return render_layout(board.name, content)
}

fn thread_rows(threads []db.Thread) []map[string]string {
	mut rows := []map[string]string{cap: threads.len}
	for item in threads {
		rows << {
			'board_slug':  item.board_slug
			'thread_uid':  item.uid
			'subject':     item.subject
			'body':        item.body
			'author_name': item.author_name
			'author_id':   item.author_id
			'created_at':  item.created_at
			'post_short':  short_ref(item.uid)
			'reply_label': reply_label(item.reply_count)
		}
	}
	return rows
}

fn reply_values(board boards.Board, item db.Thread, reply db.Post, depth int) map[string]string {
	// A stored empty target means the opening post, so link to its anchor.
	target_uid := if reply.reply_to_uid == '' { item.uid } else { reply.reply_to_uid }
	// Cap the visual nesting depth so long chains stay on screen.
	display_depth := if depth > 4 { 4 } else { depth }
	return {
		'board_slug':       board.slug
		'thread_uid':       item.uid
		'post_uid':         reply.uid
		'post_short':       short_ref(reply.uid)
		'reply_body':       reply.body
		'reply_author':     reply.author_name
		'reply_author_id':  reply.author_id
		'reply_created_at': reply.created_at
		'reply_to_uid':     target_uid
		'reply_to_short':   short_ref(target_uid)
		'reply_depth':      '${display_depth}'
	}
}

fn reply_parent_uid(reply db.Post, thread_uid string, known map[string]bool) string {
	if reply.reply_to_uid == '' || reply.reply_to_uid == thread_uid {
		return thread_uid
	}
	if known[reply.reply_to_uid] or { false } {
		return reply.reply_to_uid
	}
	return thread_uid
}

fn short_ref(uid string) string {
	return if uid.len > 8 { uid[..8] } else { uid }
}

fn reply_label(count int) string {
	return if count == 1 { '1 reply' } else { '${count} replies' }
}

fn render_thread(board boards.Board, item db.Thread, replies []db.Post, error_message string, draft_body string, reply_to_uid string, posting_name string, posting_id string) string {
	mut content := render(thread_template, {
		'board_slug':     board.slug
		'board_label':    board.label()
		'thread_uid':     item.uid
		'thread_short':   short_ref(item.uid)
		'subject':        item.subject
		'body':           item.body
		'author_name':    item.author_name
		'author_id':      item.author_id
		'created_at':     item.created_at
		'reply_label':    reply_label(item.reply_count)
		'draft_error':    error_message
		'draft_body':     draft_body
		'draft_reply_to': reply_to_uid
		'posting_name':   posting_name
		'posting_id':     posting_id
	})
	target_html := if reply_to_uid != '' {
		'<p class="reply-target">Replying to &gt;&gt;${escape_html(short_ref(reply_to_uid))} <a href="/${board.slug}/${item.uid}/#reply-box">(clear)</a></p>'
	} else {
		''
	}
	content = content.replace('{{reply_target_html}}', target_html)
	content = content.replace('{{replies_html}}', replies_html(board, item, replies))
	return render_layout(board.name, content)
}

// replies_html nests each answer inside the post it answers.
fn replies_html(board boards.Board, item db.Thread, replies []db.Post) string {
	mut known := map[string]bool{}
	for reply in replies {
		known[reply.uid] = true
	}
	mut children := map[string][]db.Post{}
	for reply in replies {
		parent_uid := reply_parent_uid(reply, item.uid, known)
		mut siblings := children[parent_uid] or { []db.Post{} }
		siblings << reply
		children[parent_uid] = siblings
	}
	mut out := nested_replies_html(board, item, children, item.uid, 1, []string{})
	// Keep any reply whose parent chain never reaches the opening post.
	for reply in replies {
		if !out.contains('id="post-${reply.uid}"') {
			out += nested_reply_html(board, item, children, reply, 1, [reply.uid])
		}
	}
	return out
}

fn nested_replies_html(board boards.Board, item db.Thread, children map[string][]db.Post, parent_uid string, depth int, ancestors []string) string {
	mut out := ''
	for child in children[parent_uid] or { []db.Post{} } {
		if child.uid in ancestors {
			continue
		}
		mut next_ancestors := ancestors.clone()
		next_ancestors << child.uid
		out += nested_reply_html(board, item, children, child, depth, next_ancestors)
	}
	return out
}

fn nested_reply_html(board boards.Board, item db.Thread, children map[string][]db.Post, reply db.Post, depth int, ancestors []string) string {
	children_html := nested_replies_html(board, item, children, reply.uid, depth + 1, ancestors)
	mut wrapped := ''
	if children_html != '' {
		// Start nested replies hidden so threads stay scannable.
		count := descendant_count(children, reply.uid, ancestors)
		wrapped = '<details class="reply-children"><summary><span class="collapse-hide">Hide replies</span><span class="collapse-show">Show replies (${count})</span></summary><div class="reply-list">${children_html}</div></details>\n'
	}
	mut html := render(reply_template, reply_values(board, item, reply, depth))
	return html.replace('{{children_html}}', wrapped)
}

fn descendant_count(children map[string][]db.Post, parent_uid string, ancestors []string) int {
	mut count := 0
	for child in children[parent_uid] or { []db.Post{} } {
		if child.uid in ancestors {
			continue
		}
		mut next_ancestors := ancestors.clone()
		next_ancestors << child.uid
		count += 1 + descendant_count(children, child.uid, next_ancestors)
	}
	return count
}

fn render_login(error_message string) string {
	content := render(login_template, {
		'error': error_message
	})
	return render_layout('Log in', content)
}

fn render_register(error_message string) string {
	content := render(register_template, {
		'error': error_message
	})
	return render_layout('Register', content)
}

fn render_settings(posting_name string, posting_id string, current_alias string, error_message string) string {
	content := render(settings_template, {
		'posting_name':  posting_name
		'posting_id':    posting_id
		'current_alias': current_alias
		'error':         error_message
	})
	return render_layout('Account settings', content)
}

fn render_rules() string {
	return render_layout('Rules', rules_template)
}

fn render_faq() string {
	return render_layout('FAQ', faq_template)
}

fn render_not_found() string {
	return render_layout('Not found', not_found_template)
}

fn render_error() string {
	return render_layout('Error', error_template)
}

fn board_rows(list []boards.Board) []map[string]string {
	mut rows := []map[string]string{cap: list.len}
	for board in list {
		rows << {
			'board_slug':  board.slug
			'board_label': board.label()
			'board_name':  board.name
		}
	}
	return rows
}

fn escape_html(value string) string {
	return value.replace('&', '&amp;').replace('"', '&quot;').replace("'", '&#39;').replace('<',
		'&lt;').replace('>', '&gt;')
}
