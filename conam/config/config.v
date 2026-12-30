module config

import json2
import os

const default_path = '/etc/conam/config.json'

pub struct Config {
pub mut:
	web_addr     string = ':8080'
	data_dir     string = '/var/lib/conam'
	database_url string
	flags        map[string]bool = map[string]bool{}
}

// load reads the config file, fills in missing flag defaults, then applies environment overrides.
// Missing flag keys are written back to the config file when it is writable.
// When the file is read-only the defaults apply in memory for that run only.
// A missing default config file is fine, but a missing file named by CONAM_CONFIG is an error.
pub fn load() !Config {
	path := os.getenv('CONAM_CONFIG')
	mut cfg := Config{}
	mut source_path := ''
	if path != '' {
		if !os.exists(path) {
			return error('config file not found: ${path}')
		}
		cfg = json2.decode[Config](os.read_file(path)!)!
		source_path = path
	} else if os.exists(default_path) {
		cfg = json2.decode[Config](os.read_file(default_path)!)!
		source_path = default_path
	}
	if source_path != '' {
		fill_missing_flags(mut cfg, source_path)
	}
	cfg.web_addr = env_or('CONAM_WEB_ADDR', cfg.web_addr)
	cfg.data_dir = env_or('CONAM_DATA_DIR', cfg.data_dir)
	cfg.database_url = env_or('CONAM_DATABASE_URL', cfg.database_url)
	return cfg
}

fn flag_defaults() map[string]bool {
	return {}
}

// fill_missing_flags adds default values for flag keys missing from the file.
fn fill_missing_flags(mut cfg Config, source_path string) {
	if cfg.flags.len == 0 {
		cfg.flags = map[string]bool{}
	}
	mut dirty := false
	for flag, value in flag_defaults() {
		if flag !in cfg.flags {
			cfg.flags[flag] = value
			dirty = true
		}
	}
	if !dirty {
		return
	}
	persist_config(cfg, source_path) or {
		eprintln('conam config: could not write updated defaults to ${source_path}: ${err}')
	}
}

// persist_config atomically replaces the config file with the encoded config.
fn persist_config(cfg Config, path string) ! {
	staged := '${path}.new-${os.getpid()}'
	defer {
		os.rm(staged) or {}
	}
	os.write_file(staged, json2.encode(cfg) + '\n')!
	os.chmod(staged, 0o600)!
	os.rename(staged, path)!
	os.chmod(path, 0o600)!
}

// enabled reports whether a feature flag is set.
pub fn (c Config) enabled(flag string) bool {
	return c.flags[flag]
}

fn env_or(name string, fallback string) string {
	value := os.getenv(name)
	if value == '' {
		return fallback
	}
	return value
}
