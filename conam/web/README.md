# Web

- Server-rendered HTML over `net.http`.
- Board data comes from the `db.Store` interface, never a database driver directly.
- Templates and CSS are embedded with `$embed_file` (`html/`, `css/`).

## Files

- `web.v` - server, routing, shared responses.
- `assets.v` - templates, rendering, escaping.

## Routes

- Boards: `GET /`, `GET /<slug>/` for each board slug (for example `/a/`, `/cal/`).
- `GET /<slug>` redirects to `/<slug>/`.
- Rules: `GET /rules/` (`GET /rules` redirects to `/rules/`).
- FAQ: `GET /faq/` (`GET /faq` redirects to `/faq/`).
- Assets: `GET /style.css`.
- Anything else returns the not-found page.

## Templates

- `{{placeholders}}` are HTML-escaped.
- `{{#name}}...{{/name}}` repeats per item.
- Listen address: `web_addr` or `CONAM_WEB_ADDR` (default `:8080`).
