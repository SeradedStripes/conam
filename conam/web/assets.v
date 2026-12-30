module web

import boards
import db

const layout_template = $embed_file('html/layout.html').to_string()
const index_template = $embed_file('html/boards/index.html').to_string()
const board_template = $embed_file('html/boards/board.html').to_string()
const rules_template = $embed_file('html/boards/rules.html').to_string()
const faq_template = $embed_file('html/boards/faq.html').to_string()
const not_found_template = $embed_file('html/errors/not_found.html').to_string()
const error_template = $embed_file('html/errors/error.html').to_string()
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

fn render_index(list []boards.Board) string {
	mut content := render_section(index_template, 'boards', board_rows(list))
	content = render(content, {
		'empty_boards': if list.len == 0 { 'No boards yet.' } else { '' }
	})
	return render_layout('Boards', content)
}

fn render_board(board boards.Board, threads []db.Thread, error_message string, subject string, body string) string {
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
			'subject':     item.subject
			'body':        item.body
			'author_name': item.author_name
			'author_id':   item.author_id
			'created_at':  item.created_at
		}
	}
	return rows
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
