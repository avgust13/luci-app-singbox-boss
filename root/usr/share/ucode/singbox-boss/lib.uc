/*
 * SPDX-License-Identifier: GPL-2.0-only
 *
 * singbox-boss shared library: helpers, outbound builders, config generator
 * and share-link / subscription parsers.
 *
 * Loaded as:  const lib = loadfile('/usr/share/ucode/singbox-boss/lib.uc')();
 * (installed at /usr/share/ucode/singbox-boss/lib.uc)
 *
 * Targets sing-box >= 1.11 schema idioms:
 *   - block outbound      -> route rule { "action": "reject" }
 *   - dns outbound        -> route rule { "protocol": "dns", "action": "hijack-dns" }
 *   - inbound sniff option -> route rule { "action": "sniff" }
 *   - wireguard           -> endpoint (NOT emitted here; both hops are proxies)
 */

'use strict';

/* ---- constants ---- */
const CFG       = 'singbox-boss';
const SB_DIR    = '/etc/sing-box';
const SB_CONFIG = '/etc/sing-box/config.json';
const SB_PREV   = '/etc/sing-box/config.previous.json';
const SB_GOOD   = '/etc/sing-box/config.backup.json';
const RUN_DIR   = '/var/run/singbox-boss';
const KS_FILE   = '/etc/nftables.d/30-singbox-boss-ks.nft';

/* ---- generic helpers ---- */
function isEmpty(v) {
	return !v || v === 'nil' || (type(v) in ['array', 'object'] && length(v) === 0);
}

function strToBool(v) {
	return (v === '1' || v === 1 || v === true) || null;
}

function strToInt(v) {
	return !isEmpty(v) ? (int(v) || null) : null;
}

function toJSON(x) {
	return sprintf('%.J', x);
}

function shellQuote(s) {
	return `'${replace(s ?? '', "'", "'\\''")}'`;
}

/* djb2 hash -> 8 hex chars; used to derive stable server section ids. */
function hashId(str) {
	str = '' + (str ?? '');
	let h = 5381;
	const n = length(str);
	for (let i = 0; i < n; i++)
		h = ((h * 33) + ord(substr(str, i, 1))) & 0xffffffff;
	return sprintf('%08x', h);
}

/* Stable identity of a server across subscription refreshes: hash every
 * connection field except the cosmetic label. Using only host+uuid collapsed
 * servers that share an IP/UUID but differ by SNI / reality params (common in
 * subscriptions where many cities front the same backend) down to one id. */
function serverFingerprint(s) {
	let ks = sort(keys(s));
	let parts = [];
	for (let k in ks)
		if (k != 'label')
			push(parts, `${k}=${s[k] ?? ''}`);
	return join('|', parts);
}

/* Deterministic UCI section name for a server (idempotent re-imports). */
function serverId(s) {
	return 'srv_' + hashId(serverFingerprint(s));
}

function asList(v) {
	if (type(v) === 'array')
		return v;
	return isEmpty(v) ? [] : [ v ];
}

/* Drop null / '' / empty containers recursively (kanged from homeproxy). */
function removeBlankAttrs(res) {
	let content;
	if (type(res) === 'object') {
		content = {};
		map(keys(res), (k) => {
			if (type(res[k]) in ['array', 'object'])
				content[k] = removeBlankAttrs(res[k]);
			else if (res[k] !== null && res[k] !== '')
				content[k] = res[k];
		});
	} else if (type(res) === 'array') {
		content = [];
		map(res, (k) => {
			if (type(k) in ['array', 'object'])
				push(content, removeBlankAttrs(k));
			else if (k !== null && k !== '')
				push(content, k);
		});
	} else
		return res;
	return content;
}

/* Treat anything that is purely digits/dots or contains a colon as an IP literal. */
function isIPLiteral(h) {
	if (isEmpty(h))
		return false;
	return (match(h, /^[0-9.]+$/) != null) || (index(h, ':') >= 0);
}

/* ---- base64 / url helpers (for share links) ---- */
function decodeBase64Str(str) {
	if (isEmpty(str))
		return null;
	str = replace(trim(str), /\s+/g, '');   /* strip wrapped/multiline base64 whitespace */
	str = replace(str, '_', '/');
	str = replace(str, '-', '+');
	const padding = length(str) % 4;
	if (padding)
		str = str + substr('====', padding);
	return b64dec(str);
}

function hexNibble(c) {
	const n = ord(c);
	if (n >= 48 && n <= 57)  return n - 48;        /* 0-9 */
	if (n >= 65 && n <= 70)  return n - 55;        /* A-F */
	if (n >= 97 && n <= 102) return n - 87;        /* a-f */
	return 0;
}

function urldecode(s) {
	if (type(s) !== 'string')
		return s;
	s = replace(s, '+', ' ');
	s = replace(s, /%([0-9a-fA-F]{2})/g, (m, h) =>
		chr(hexNibble(substr(h, 0, 1)) * 16 + hexNibble(substr(h, 1, 1))));
	return s;
}

function parseQuery(qs) {
	let out = {};
	if (isEmpty(qs))
		return out;
	for (let pair in split(qs, '&')) {
		if (!pair)
			continue;
		const eq = index(pair, '=');
		if (eq < 0)
			out[urldecode(pair)] = '';
		else
			out[urldecode(substr(pair, 0, eq))] = urldecode(substr(pair, eq + 1));
	}
	return out;
}

/* ---- TLS / transport / outbound builders ---- */
function buildTLS(cfg) {
	const want = strToBool(cfg.tls) || strToBool(cfg.reality);
	if (!want)
		return null;

	let tls = { enabled: true };
	if (!isEmpty(cfg.sni))
		tls.server_name = cfg.sni;
	if (!isEmpty(cfg.alpn))
		tls.alpn = asList(split(cfg.alpn, ','));
	if (strToBool(cfg.insecure))
		tls.insecure = true;
	if (!isEmpty(cfg.fingerprint))
		tls.utls = { enabled: true, fingerprint: cfg.fingerprint };

	if (strToBool(cfg.reality)) {
		tls.reality = {
			enabled: true,
			public_key: cfg.public_key,
			short_id: cfg.short_id
		};
		/* Reality requires uTLS; default to chrome if not provided. */
		if (!tls.utls)
			tls.utls = { enabled: true, fingerprint: 'chrome' };
	}
	return tls;
}

function buildTransport(cfg) {
	const net = cfg.network || 'tcp';
	if (net === 'tcp' || net === '')
		return null;             /* raw TCP -> no transport block */

	if (net === 'ws') {
		let t = { type: 'ws' };
		if (!isEmpty(cfg.ws_path)) t.path = cfg.ws_path;
		if (!isEmpty(cfg.ws_host)) t.headers = { Host: cfg.ws_host };
		return t;
	}
	if (net === 'grpc') {
		let t = { type: 'grpc' };
		if (!isEmpty(cfg.grpc_service_name)) t.service_name = cfg.grpc_service_name;
		return t;
	}
	if (net === 'http') {
		let t = { type: 'http' };
		if (!isEmpty(cfg.host)) t.host = asList(split(cfg.host, ','));
		if (!isEmpty(cfg.ws_path)) t.path = cfg.ws_path;
		return t;
	}
	if (net === 'httpupgrade') {
		let t = { type: 'httpupgrade' };
		if (!isEmpty(cfg.ws_host)) t.host = cfg.ws_host;
		if (!isEmpty(cfg.ws_path)) t.path = cfg.ws_path;
		return t;
	}
	return null;
}

/*
 * Build a sing-box outbound object from a UCI section.
 * cfg     : uci section (get_all) for blancvpn or a server
 * tag     : outbound tag
 * detour  : optional tag to dial this outbound's connection through
 */
function buildOutbound(cfg, tag, detour) {
	if (!cfg || isEmpty(cfg.server))
		return null;

	const proto = cfg.protocol || 'vless';
	let o = {
		type: proto,
		tag: tag,
		server: cfg.server,
		server_port: strToInt(cfg.server_port)
	};

	switch (proto) {
	case 'vless':
		o.uuid = cfg.uuid;
		if (!isEmpty(cfg.flow)) o.flow = cfg.flow;
		let vtls = buildTLS(cfg); if (vtls) o.tls = vtls;
		let vtr = buildTransport(cfg); if (vtr) o.transport = vtr;
		break;
	case 'vmess':
		o.uuid = cfg.uuid;
		o.security = cfg.security || 'auto';
		o.alter_id = strToInt(cfg.alter_id) || 0;
		let mtls = buildTLS(cfg); if (mtls) o.tls = mtls;
		let mtr = buildTransport(cfg); if (mtr) o.transport = mtr;
		break;
	case 'trojan':
		o.password = cfg.password;
		let ttls = buildTLS(cfg); o.tls = ttls || { enabled: true };
		if (!isEmpty(cfg.sni) && isEmpty(o.tls.server_name)) o.tls.server_name = cfg.sni;
		let ttr = buildTransport(cfg); if (ttr) o.transport = ttr;
		break;
	case 'shadowsocks':
		o.method = cfg.method;
		o.password = cfg.password;
		break;
	case 'hysteria2':
		o.password = cfg.password;
		if (!isEmpty(cfg.up_mbps)) o.up_mbps = strToInt(cfg.up_mbps);
		if (!isEmpty(cfg.down_mbps)) o.down_mbps = strToInt(cfg.down_mbps);
		if (!isEmpty(cfg.obfs_password))
			o.obfs = { type: 'salamander', password: cfg.obfs_password };
		o.tls = buildTLS(cfg) || { enabled: true };
		if (!isEmpty(cfg.sni) && isEmpty(o.tls.server_name)) o.tls.server_name = cfg.sni;
		break;
	case 'tuic':
		o.uuid = cfg.uuid;
		o.password = cfg.password;
		o.congestion_control = cfg.congestion_control || 'bbr';
		o.tls = buildTLS(cfg) || { enabled: true };
		if (!isEmpty(cfg.sni) && isEmpty(o.tls.server_name)) o.tls.server_name = cfg.sni;
		break;
	default:
		return null;
	}

	if (!isEmpty(detour))
		o.detour = detour;
	return o;
}

/*
 * Resolve main.chain into an ordered list of existing server section ids,
 * skipping ids whose server is gone or whose pool is disabled.
 */
function chainServerIds(uci) {
	const main = uci.get_all(CFG, 'main') || {};
	let raw = main.chain;
	if (type(raw) !== 'array')
		raw = isEmpty(raw) ? [] : [ raw ];

	let servers = {};
	uci.foreach(CFG, 'server', (s) => { servers[s['.name']] = s; });
	let poolDisabled = {};
	uci.foreach(CFG, 'pool', (p) => { if (p.enabled === '0') poolDisabled[p['.name']] = true; });

	let out = [];
	for (let id in raw) {
		const s = servers[id];
		if (!s) continue;
		if (!isEmpty(s.pool) && poolDisabled[s.pool]) continue;
		push(out, id);
	}
	return out;
}

/*
 * Generate the full sing-box config object from a loaded uci cursor.
 * Returns a plain object (blank attrs removed). Caller serialises with toJSON().
 */
function generateConfig(uci) {
	const main = uci.get_all(CFG, 'main') || {};
	const dnsc = uci.get_all(CFG, 'dns') || {};

	const blockV6 = strToBool(main.block_ipv6);

	let servers = {};
	uci.foreach(CFG, 'server', (s) => { servers[s['.name']] = s; });

	/* hostnames of hop servers must resolve directly (avoid DNS loop) */
	let hopHosts = [];
	const noteHost = (h) => { if (!isEmpty(h) && !isIPLiteral(h)) push(hopHosts, h); };

	/* ---- outbounds: walk the ordered chain, stacking detours ----
	 * chain[0] is the hop nearest the router (dialed first, no detour); each
	 * subsequent hop is dialed THROUGH the previous one; the last hop is the
	 * exit (route.final). An empty chain leaves finalOut = 'direct' => DIRECT. */
	let outbounds = [ { type: 'direct', tag: 'direct' } ];
	let finalOut = 'direct';
	let prevTag = null;
	let nhops = 0;
	for (let id in chainServerIds(uci)) {
		const s = servers[id];
		const tag = `hop${nhops}`;
		const o = buildOutbound(s, tag, prevTag);
		if (o) {
			push(outbounds, o);
			noteHost(s.server);
			prevTag = tag;
			finalOut = tag;
			nhops++;
		}
	}
	const firstHop = (nhops > 0) ? 'hop0' : 'direct';

	/* ---- DNS ---- */
	let dns = {
		servers: [
			{ tag: 'dns-direct', address: dnsc.direct || '223.5.5.5', detour: 'direct' }
		],
		rules: [],
		strategy: blockV6 ? 'ipv4_only' : (dnsc.strategy || 'prefer_ipv4'),
		final: 'dns-direct',
		independent_cache: true
	};
	if (finalOut !== 'direct') {
		push(dns.servers, {
			tag: 'dns-remote',
			address: dnsc.remote || 'https://1.1.1.1/dns-query',
			detour: finalOut
		});
		dns.final = 'dns-remote';
	}
	if (length(hopHosts))
		push(dns.rules, { domain: hopHosts, server: 'dns-direct' });

	/* optional fake-ip (experimental; legacy 1.11 form) */
	if (strToBool(dnsc.fakeip) && finalOut !== 'direct') {
		push(dns.servers, { tag: 'dns-fake', address: 'fakeip' });
		dns.fakeip = { enabled: true, inet4_range: '198.18.0.0/15' };
		push(dns.rules, { query_type: blockV6 ? [ 'A' ] : [ 'A', 'AAAA' ], server: 'dns-fake' });
	}

	/* ---- route ---- */
	let route = {
		auto_detect_interface: true,
		final: finalOut,
		rules: [
			{ action: 'sniff' },
			{ protocol: 'dns', action: 'hijack-dns' },
			{ ip_is_private: true, outbound: 'direct' }
		]
	};

	/* per-domain rules from UCI 'rule' sections */
	uci.foreach(CFG, 'rule', (r) => {
		if (!strToBool(r.enabled))
			return;
		let domains = asList(r.domain);
		if (!length(domains))
			return;
		let rule = { domain_suffix: domains };
		const act = r.action || 'chain';
		if (act === 'block')
			rule.action = 'reject';
		else if (act === 'direct')
			rule.outbound = 'direct';
		else if (act === 'first_hop' || act === 'blancvpn')
			rule.outbound = firstHop;
		else
			rule.outbound = finalOut;     /* chain */
		push(route.rules, rule);
	});

	/* ---- inbound (transparent TUN gateway) ---- */
	let tunAddr = [ main.tun_address || '172.18.0.1/30' ];
	let inbound = {
		type: 'tun',
		tag: 'tun-in',
		interface_name: main.tun_name || 'singbox0',
		address: tunAddr,
		auto_route: true,
		auto_redirect: true,
		strict_route: true,
		stack: 'system'
	};

	/* ---- assemble ---- */
	let config = {
		log: { level: main.log_level || 'info', timestamp: true },
		dns: dns,
		inbounds: [ inbound ],
		outbounds: outbounds,
		route: route
	};

	return removeBlankAttrs(config);
}

/* ---- share-link / subscription parsers ----
 * Each returns a flat object of UCI option name -> value (a 'server' section),
 * or null on failure. The caller assigns a section name and writes UCI.
 */
function splitHostPort(s) {
	/* host:port, supports [v6]:port */
	let m = match(s, /^\[(.+)\]:(\d+)$/);
	if (m) return { host: m[1], port: m[2] };
	m = match(s, /^(.+):(\d+)$/);
	if (m) return { host: m[1], port: m[2] };
	return { host: s, port: null };
}

function parseVless(uri, frag) {
	/* vless://uuid@host:port?params#label */
	let body = substr(uri, 8);
	let at = index(body, '@');
	if (at < 0) return null;
	let uuid = substr(body, 0, at);
	let rest = substr(body, at + 1);
	let q = '';
	let qi = index(rest, '?');
	if (qi >= 0) { q = substr(rest, qi + 1); rest = substr(rest, 0, qi); }
	let hp = splitHostPort(rest);
	let p = parseQuery(q);
	let sec = p.security || 'none';
	let s = {
		protocol: 'vless',
		label: frag || hp.host,
		server: hp.host,
		server_port: hp.port,
		uuid: uuid,
		flow: p.flow || '',
		sni: p.sni || p.peer || '',
		fingerprint: p.fp || '',
		network: p.type || 'tcp'
	};
	if (sec === 'reality') {
		s.reality = '1';
		s.public_key = p.pbk || '';
		s.short_id = p.sid || '';
		s.tls = '1';
	} else if (sec === 'tls') {
		s.tls = '1';
	}
	if (!isEmpty(p.serviceName)) s.grpc_service_name = p.serviceName;
	if (!isEmpty(p.path)) s.ws_path = p.path;
	if (!isEmpty(p.host)) s.ws_host = p.host;
	return s;
}

function parseTrojan(uri, frag) {
	let body = substr(uri, 9);
	let at = index(body, '@');
	if (at < 0) return null;
	let pw = urldecode(substr(body, 0, at));
	let rest = substr(body, at + 1);
	let q = '';
	let qi = index(rest, '?');
	if (qi >= 0) { q = substr(rest, qi + 1); rest = substr(rest, 0, qi); }
	let hp = splitHostPort(rest);
	let p = parseQuery(q);
	return {
		protocol: 'trojan',
		label: frag || hp.host,
		server: hp.host,
		server_port: hp.port,
		password: pw,
		sni: p.sni || p.peer || '',
		tls: '1',
		network: p.type || 'tcp'
	};
}

function parseHysteria2(uri, frag) {
	let body = substr(uri, index(uri, '://') + 3);
	let at = index(body, '@');
	if (at < 0) return null;
	let pw = urldecode(substr(body, 0, at));
	let rest = substr(body, at + 1);
	let q = '';
	let qi = index(rest, '?');
	if (qi >= 0) { q = substr(rest, qi + 1); rest = substr(rest, 0, qi); }
	let hp = splitHostPort(rest);
	let p = parseQuery(q);
	return {
		protocol: 'hysteria2',
		label: frag || hp.host,
		server: hp.host,
		server_port: hp.port,
		password: pw,
		sni: p.sni || '',
		insecure: (p.insecure === '1') ? '1' : '',
		obfs_password: p['obfs-password'] || ''
	};
}

function parseShadowsocks(uri, frag) {
	/* ss://base64(method:password)@host:port  OR  ss://base64(method:password@host:port) */
	let body = substr(uri, 5);
	let at = index(body, '@');
	let method, pw, hp;
	if (at >= 0) {
		let userinfo = substr(body, 0, at);
		let dec = decodeBase64Str(userinfo) || userinfo;
		let ci = index(dec, ':');
		method = substr(dec, 0, ci);
		pw = substr(dec, ci + 1);
		let rest = substr(body, at + 1);
		let qi = index(rest, '?');
		if (qi >= 0) rest = substr(rest, 0, qi);
		hp = splitHostPort(rest);
	} else {
		let dec = decodeBase64Str(body);
		if (!dec) return null;
		let at2 = index(dec, '@');
		let cred = substr(dec, 0, at2);
		let ci = index(cred, ':');
		method = substr(cred, 0, ci);
		pw = substr(cred, ci + 1);
		hp = splitHostPort(substr(dec, at2 + 1));
	}
	return {
		protocol: 'shadowsocks',
		label: frag || hp.host,
		server: hp.host,
		server_port: hp.port,
		method: method,
		password: pw
	};
}

function parseVmess(uri) {
	/* vmess://base64(json) */
	let dec = decodeBase64Str(substr(uri, 8));
	if (!dec) return null;
	let j;
	try { j = json(dec); } catch (e) { return null; }
	if (type(j) !== 'object') return null;
	let s = {
		protocol: 'vmess',
		label: j.ps || j.add,
		server: j.add,
		server_port: `${j.port}`,
		uuid: j.id,
		alter_id: `${j.aid || 0}`,
		security: j.scy || 'auto',
		network: j.net || 'tcp',
		sni: j.sni || j.host || '',
		ws_host: j.host || '',
		ws_path: j.path || ''
	};
	if (j.tls === 'tls') s.tls = '1';
	return s;
}

function parseShareLink(uri) {
	if (isEmpty(uri) || type(uri) !== 'string')
		return null;
	uri = trim(uri);

	/* pull #fragment (label) */
	let frag = '';
	let hi = index(uri, '#');
	if (hi >= 0) { frag = urldecode(substr(uri, hi + 1)); uri = substr(uri, 0, hi); }

	if (substr(uri, 0, 8) === 'vless://')       return parseVless(uri, frag);
	if (substr(uri, 0, 9) === 'trojan://')      return parseTrojan(uri, frag);
	if (substr(uri, 0, 12) === 'hysteria2://')  return parseHysteria2(uri, frag);
	if (substr(uri, 0, 8) === 'hy2://')         return parseHysteria2(uri, frag);
	if (substr(uri, 0, 5) === 'ss://')          return parseShadowsocks(uri, frag);
	if (substr(uri, 0, 8) === 'vmess://')       return parseVmess(uri);
	return null;
}

/* body may be raw (newline-separated links) or base64 of the same */
function parseSubscription(body) {
	if (isEmpty(body))
		return [];
	body = trim(body);
	/* if it doesn't look like links, try base64-decoding the whole thing */
	if (!match(body, /:\/\//)) {
		let dec = decodeBase64Str(body);
		if (dec) body = dec;
	}
	let out = [];
	for (let line in split(body, /\r?\n/)) {
		line = trim(line);
		if (isEmpty(line))
			continue;
		let s = parseShareLink(line);
		if (s) push(out, s);
	}
	return out;
}

/* Legacy ucode module exports (the caller does loadfile(...)() to get this). */
return {
	CFG: CFG,
	SB_DIR: SB_DIR,
	SB_CONFIG: SB_CONFIG,
	SB_PREV: SB_PREV,
	SB_GOOD: SB_GOOD,
	RUN_DIR: RUN_DIR,
	KS_FILE: KS_FILE,
	isEmpty: isEmpty,
	strToBool: strToBool,
	strToInt: strToInt,
	toJSON: toJSON,
	shellQuote: shellQuote,
	removeBlankAttrs: removeBlankAttrs,
	decodeBase64Str: decodeBase64Str,
	urldecode: urldecode,
	parseQuery: parseQuery,
	buildOutbound: buildOutbound,
	generateConfig: generateConfig,
	parseShareLink: parseShareLink,
	parseSubscription: parseSubscription,
	hashId: hashId,
	serverFingerprint: serverFingerprint,
	serverId: serverId,
	chainServerIds: chainServerIds
};
