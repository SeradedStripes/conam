module main

import config
import db
import dev
import web

fn main() {
	run() or {
		eprintln('conam: ${err}')
		exit(1)
	}
}

fn run() ! {
	cfg := config.load()!
	if cfg.database_url == '' {
		eprintln('conam: CONAM_DATABASE_URL is not set, using the in-memory dev store')
		web.run(cfg.web_addr, dev.new_store())
		return
	}
	mut client := db.new_postgres(cfg.database_url)!
	client.init()!
	web.run(cfg.web_addr, client)
}
