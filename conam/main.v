module main

import config
import web

fn main() {
	run() or {
		eprintln('conam: ${err}')
		exit(1)
	}
}

fn run() ! {
	cfg := config.load()!
	web.run(cfg.web_addr)
}
