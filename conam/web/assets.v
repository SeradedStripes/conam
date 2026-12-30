module web

import boards

const layout_template = $embed_file('html/layout.html').to_string()
const index_template = $embed_file('html/boards/index.html').to_string()
const board_template = $embed_file('html/boards/board.html').to_string()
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
	return layout_template.replace('{{title}}', escape_html(title)).replace('{{content}}', content).replace('{{version}}', escape_html(version_label()))
}

fn version_label() string {
	if version.starts_with('v') {
		return version
	}
	return 'v${version}'
}

// format_load_time renders an elapsed duration in ns, ms, or s.
fn format_load_time(elapsed_ns i64) string {
	if elapsed_ns < 1000000 {
		if elapsed_ns < 0 {
			return '0 ns'
		}
		return '${elapsed_ns} ns'
	}
	if elapsed_ns < 1000000000 {
		return '${f64(elapsed_ns) / 1000000.0:.2f} ms'
	}
	seconds := f64(elapsed_ns) / 1000000000.0
	if seconds < 60.0 {
		return '${seconds:.2f} s'
	}
	minutes := int(seconds) / 60
	remaining := seconds - f64(minutes * 60)
	return '${minutes}m ${remaining:.1f}s'
}

fn render_index(list []boards.Board) string {
	mut content := render_section(index_template, 'boards', board_rows(list))
	content = render(content, {
		'empty_boards': if list.len == 0 { 'No boards yet.' } else { '' }
	})
	return render_layout('Boards', content)
}

fn render_board(board boards.Board) string {
	note := if board.donor_only_threads {
		'Only Donors can create threads on this board. Anyone can participate in existing threads.'
	} else {
		''
	}
	content := render(board_template, {
		'board_label':       board.label()
		'board_name':        board.name
		'board_description': board.description
		'board_note':        note
	})
	return render_layout(board.name, content)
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
			'board_slug':        board.slug
			'board_label':       board.label()
			'board_name':        board.name
			'board_description': board.description
		}
	}
	return rows
}

fn escape_html(value string) string {
	return value.replace('&', '&amp;').replace('"', '&quot;').replace("'", '&#39;').replace('<',
		'&lt;').replace('>', '&gt;')
}
