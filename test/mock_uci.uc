'use strict';
/*
 * Minimal in-memory UCI cursor for offline testing of generateConfig().
 *   loadfile('.../mock_uci.uc')()  ->  factory(scenario) -> cursor
 *
 * The cursor implements only what lib.uc uses: get_all, get, foreach.
 * A scenario is a plain object:
 *   { main:{…}, dns:{…}, servers:{ name:{…} }, pools:{ name:{…} }, rules:[ {…} ] }
 */
return function(data) {
	let byName = {};
	let byType = {};

	function add(stype, name, opts) {
		let s = {};
		for (let k in keys(opts))
			s[k] = opts[k];
		s['.name'] = name;
		s['.type'] = stype;
		s['.anonymous'] = false;
		byName[name] = s;
		if (!byType[stype]) byType[stype] = [];
		push(byType[stype], s);
	}

	if (data.main) add('singbox-boss', 'main', data.main);
	if (data.dns)  add('dns', 'dns', data.dns);
	for (let n in keys(data.servers || {})) add('server', n, data.servers[n]);
	for (let n in keys(data.pools || {}))   add('pool', n, data.pools[n]);
	let ri = 0;
	for (let r in (data.rules || [])) add('rule', `rule_${ri++}`, r);

	return {
		get_all: function(cfg, name) { return byName[name]; },
		get: function(cfg, name, opt) { let s = byName[name]; return s ? s[opt] : null; },
		foreach: function(cfg, stype, cb) {
			for (let s in (byType[stype] || []))
				cb(s);
		}
	};
};
