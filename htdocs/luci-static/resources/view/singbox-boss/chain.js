'use strict';
'require view';
'require form';
'require uci';
'require dom';

var CFG = 'singbox-boss';

function serverById(id) {
	var s = uci.get(CFG, id);
	return (s && s['.type'] === 'server') ? s : null;
}

function srvLabel(s) {
	return s.label || s.server || s['.name'];
}

function poolName(id) {
	var p = uci.get(CFG, id);
	return (p && (p.label || id)) || id;
}

var CSS =
	'.sbb-cols{display:flex;gap:16px;flex-wrap:wrap;margin-top:8px}' +
	'.sbb-col{flex:1;min-width:240px;border:1px solid var(--border-color-medium,#bbb);border-radius:5px;padding:8px}' +
	'.sbb-chain{background:rgba(127,127,127,.06)}' +
	'.sbb-col h4{margin:0 0 6px}' +
	'.sbb-poolhdr{font-weight:bold;margin:8px 0 3px;opacity:.75}' +
	'.sbb-chip{padding:6px 9px;margin:3px 0;border:1px solid var(--border-color-medium,#888);border-radius:4px;cursor:grab;background:var(--background-color-high,#fff)}' +
	'.sbb-chip.sbb-used{opacity:.45;cursor:default}' +
	'.sbb-item{display:flex;align-items:center;gap:8px;padding:6px 8px;margin:4px 0;border:1px solid var(--border-color-medium,#888);border-radius:4px;cursor:grab;background:var(--background-color-high,#fff)}' +
	'.sbb-pos{font-size:.78em;font-weight:bold;min-width:54px;opacity:.7}' +
	'.sbb-name{flex:1}' +
	'.sbb-btns button{padding:0 7px;margin-left:3px;line-height:1.6}' +
	'.sbb-direct{padding:10px;font-style:italic;opacity:.8}' +
	'.sbb-flow{padding:6px 0;font-weight:bold;word-break:break-word}' +
	'.sbb-empty{font-style:italic;opacity:.6;padding:2px 0}';

return view.extend({
	load: function() {
		return uci.load(CFG);
	},

	render: function() {
		/* ---- current chain state (drop ids whose server is gone) ---- */
		var raw = uci.get(CFG, 'main', 'chain');
		var chainIds = Array.isArray(raw) ? raw.slice() : (raw ? [ raw ] : []);
		chainIds = chainIds.filter(function(id) { return serverById(id); });

		var dragId = null;

		var availBox = E('div', { 'class': 'sbb-col' });
		var chainBox = E('div', { 'class': 'sbb-col sbb-chain' });

		function persist() {
			if (chainIds.length)
				uci.set(CFG, 'main', 'chain', chainIds);
			else
				uci.unset(CFG, 'main', 'chain');
		}

		function inChain(id) { return chainIds.indexOf(id) >= 0; }

		function addToChain(id, beforeId) {
			if (!serverById(id)) return;
			if (inChain(id))
				chainIds = chainIds.filter(function(x) { return x !== id; });
			if (beforeId != null) {
				var i = chainIds.indexOf(beforeId);
				if (i < 0) i = chainIds.length;
				chainIds.splice(i, 0, id);
			} else {
				chainIds.push(id);
			}
			persist(); renderAll();
		}

		function removeFromChain(id) {
			chainIds = chainIds.filter(function(x) { return x !== id; });
			persist(); renderAll();
		}

		function move(id, delta) {
			var i = chainIds.indexOf(id), j = i + delta;
			if (i < 0 || j < 0 || j >= chainIds.length) return;
			var t = chainIds[i]; chainIds[i] = chainIds[j]; chainIds[j] = t;
			persist(); renderAll();
		}

		/* ---- available column ---- */
		function chip(s) {
			var id = s['.name'], used = inChain(id);
			return E('div', {
				'class': 'sbb-chip' + (used ? ' sbb-used' : ''),
				'draggable': used ? 'false' : 'true',
				'dragstart': function(ev) { dragId = id; ev.dataTransfer.setData('text/plain', id); ev.dataTransfer.effectAllowed = 'copyMove'; },
				'click': function() { if (!inChain(id)) addToChain(id, null); }
			}, srvLabel(s) + (used ? ' ✓' : ''));
		}

		function renderAvail() {
			var servers = uci.sections(CFG, 'server');
			var byPool = {};
			servers.forEach(function(s) { var p = s.pool || ''; (byPool[p] = byPool[p] || []).push(s); });

			var kids = [ E('h4', {}, _('Available servers')) ];
			uci.sections(CFG, 'pool').forEach(function(p) {
				kids.push(E('div', { 'class': 'sbb-poolhdr' },
					poolName(p['.name']) + (p.type === 'subscription' ? ' (sub)' : '')));
				var list = byPool[p['.name']] || [];
				if (!list.length) kids.push(E('div', { 'class': 'sbb-empty' }, _('— empty —')));
				list.forEach(function(s) { kids.push(chip(s)); });
			});
			if ((byPool[''] || []).length) {
				kids.push(E('div', { 'class': 'sbb-poolhdr' }, _('(no pool)')));
				byPool[''].forEach(function(s) { kids.push(chip(s)); });
			}
			if (!servers.length)
				kids.push(E('div', { 'class': 'sbb-empty' }, _('No servers yet — add some on the Pools tab.')));
			dom.content(availBox, kids);
		}

		/* ---- chain column ---- */
		function chainItem(id, idx) {
			var s = serverById(id);
			return E('div', {
				'class': 'sbb-item',
				'draggable': 'true',
				'dragstart': function(ev) { dragId = id; ev.dataTransfer.setData('text/plain', id); ev.dataTransfer.effectAllowed = 'move'; },
				'dragover': function(ev) { ev.preventDefault(); },
				'drop': function(ev) { ev.preventDefault(); ev.stopPropagation(); if (dragId && dragId !== id) addToChain(dragId, id); dragId = null; }
			}, [
				E('span', { 'class': 'sbb-pos' }, idx === 0 ? _('1st hop') : ('#' + (idx + 1))),
				E('span', { 'class': 'sbb-name' }, s ? srvLabel(s) : id),
				E('span', { 'class': 'sbb-btns' }, [
					E('button', { 'class': 'cbi-button', 'click': function() { move(id, -1); } }, '▲'),
					E('button', { 'class': 'cbi-button', 'click': function() { move(id, +1); } }, '▼'),
					E('button', { 'class': 'cbi-button cbi-button-remove', 'click': function() { removeFromChain(id); } }, '✕')
				])
			]);
		}

		function renderChain() {
			var kids = [ E('h4', {}, _('Chain  (top = first hop → bottom = exit)')) ];
			if (!chainIds.length) {
				kids.push(E('div', { 'class': 'sbb-direct' }, _('Client → Internet   (DIRECT — no proxy)')));
			} else {
				kids.push(E('div', { 'class': 'sbb-flow' }, _('Client → ') +
					chainIds.map(function(id) { var s = serverById(id); return s ? srvLabel(s) : id; }).join(' → ') +
					_(' → Internet')));
				chainIds.forEach(function(id, i) { kids.push(chainItem(id, i)); });
			}
			dom.content(chainBox, kids);
		}

		function renderAll() { renderAvail(); renderChain(); }

		/* drop onto empty chain area = append */
		chainBox.addEventListener('dragover', function(ev) { ev.preventDefault(); });
		chainBox.addEventListener('drop', function(ev) { ev.preventDefault(); if (dragId) addToChain(dragId, null); dragId = null; });

		renderAll();

		var widget = E('div', { 'class': 'cbi-section' }, [
			E('h3', {}, _('Proxy chain')),
			E('p', { 'class': 'cbi-section-descr' },
				_('Drag servers from the left into the chain (or click them). The first hop is dialed by the ' +
				  'router; each next hop is reached through the previous one; the last hop is the exit. ' +
				  'An empty chain means DIRECT. Use Save & Apply below to persist.')),
			E('div', { 'class': 'sbb-cols' }, [ availBox, chainBox ])
		]);

		/* ---- scalar options (saved together with the chain) ---- */
		var m = new form.Map(CFG, _('Chain options'));
		var s = m.section(form.NamedSection, 'main', 'singbox-boss');
		s.anonymous = true;

		var o = s.option(form.Flag, 'enabled', _('Enable chain'),
			_('When disabled, applying the configuration stops sing-box.'));
		o.rmempty = false;

		o = s.option(form.Flag, 'block_ipv6', _('Block IPv6'),
			_('Drop IPv6 and force IPv4-only DNS to prevent leaks (recommended).'));
		o.default = '1';
		o.rmempty = false;

		o = s.option(form.ListValue, 'log_level', _('Log level'));
		[ 'trace', 'debug', 'info', 'warn', 'error', 'fatal', 'panic' ].forEach(function(l) { o.value(l); });
		o.default = 'info';

		return m.render().then(function(mapNode) {
			return E('div', {}, [ E('style', {}, CSS), E('h2', {}, _('Chain Builder')), widget, mapNode ]);
		});
	}
});
