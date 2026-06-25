'use strict';
'require view';
'require form';
'require uci';
'require ui';
'require dom';
'require singbox-boss.api as api';

var CFG = 'singbox-boss';

function poolLabel(sec) {
	return (sec && (sec.label || sec['.name'])) || '';
}

/* Currently selected pool id: from the URL hash (#pool=<id>) if it still
 * exists, otherwise the first pool. null when there are no pools. */
function currentPoolId() {
	var pools = uci.sections(CFG, 'pool');
	var m = location.hash.match(/(?:^#|&)pool=([^&]+)/);
	var want = m ? decodeURIComponent(m[1]) : null;
	if (want && pools.some(function(p) { return p['.name'] === want; }))
		return want;
	return pools.length ? pools[0]['.name'] : null;
}

function poolServerCount(poolId) {
	var n = 0;
	uci.sections(CFG, 'server', function(s) { if (s.pool === poolId) n++; });
	return n;
}

/* Flush staged form + uci changes to the rpcd session so the backend action
 * (which reads committed/staged UCI) can see freshly-created pools/servers.
 * This is what prevents the "Pool not found" error on unsaved pools. */
function persistThen(m, fn) {
	/* silent save: validate + write widget values into the uci.js model without
	 * re-rendering the map, then flush the staged changes to the rpcd session so
	 * the backend action can see a just-created (still "unsaved") pool. */
	return Promise.resolve(m.save(null, true)).then(function() {
		return uci.save();
	}).then(fn);
}

return view.extend({
	load: function() {
		return uci.load(CFG);
	},

	render: function() {
		var container = E('div');
		return this.drawInto(container).then(function() { return container; });
	},

	/* (Re)build the whole page for the currently-selected pool into `container`.
	 * Called again on selection change; a fresh form.Map is built each time, but
	 * unsaved edits survive because they live in the shared `uci` cache. */
	drawInto: function(container) {
		var self = this;
		var selected = currentPoolId();
		var selPool  = selected ? uci.get(CFG, selected) : null;
		var isSub    = !!(selPool && selPool.type === 'subscription');

		var m = new form.Map(CFG, _('Pools'),
			_('A pool is a group of servers. A "custom" pool holds servers you add by hand or paste ' +
			  'as links; a "subscription" pool pulls its servers from a URL and can auto-refresh. ' +
			  'Pick a pool below to manage its servers, then build the proxy path on the Chain Builder tab.'));

		/* ============ Master: Pools ============ */
		var sp = m.section(form.GridSection, 'pool', _('Pools'));
		sp.addremove = true;
		sp.anonymous = true;
		sp.nodescriptions = true;

		var o = sp.option(form.Value, 'label', _('Name'));
		o.rmempty = false;

		o = sp.option(form.ListValue, 'type', _('Type'));
		o.value('custom', _('Custom'));
		o.value('subscription', _('Subscription'));
		o.default = 'custom';

		o = sp.option(form.Flag, 'enabled', _('Enabled'));
		o.default = '1';
		o.rmempty = false;

		o = sp.option(form.Value, 'sub_url', _('Subscription URL'));
		o.placeholder = 'https://…';
		o.depends('type', 'subscription');

		o = sp.option(form.Value, 'sub_interval', _('Refresh (hours)'), _('0 = manual only'));
		o.datatype = 'uinteger';
		o.default = '24';
		o.depends('type', 'subscription');

		/* How many servers each pool holds (selection is via the dropdown below). */
		o = sp.option(form.DummyValue, '_count', _('Servers'));
		o.cfgvalue = function(section_id) { return '' + poolServerCount(section_id); };

		/* ============ Detail: Servers of the selected pool ============ */
		var desc = isSub
			? _('These servers come from the subscription and are replaced on every refresh — edits here are not kept.')
			: _('Add, edit, or delete the servers in this pool. You can also paste vless:// links using the box above.');

		var ss = m.section(form.GridSection, 'server',
			selected ? _('Servers in “%s”').format(poolLabel(selPool)) : _('Servers'), desc);
		ss.anonymous = true;
		ss.sortable = true;
		ss.nodescriptions = true;
		ss.addremove = !!selected && !isSub;   /* custom → CRUD; subscription → read-only */
		ss.addbtntitle = _('Add server');

		/* Show only the selected pool's servers. */
		ss.filter = function(section_id) {
			return uci.get(CFG, section_id, 'pool') === selected;
		};

		/* New servers are stamped with the selected pool so they stay visible. */
		ss.handleAdd = function(ev, name) {
			var sid = uci.add(CFG, 'server', name);
			uci.set(CFG, sid, 'pool', selected);
			this.addedSection = sid;
			return this.renderMoreOptionsModal(sid);
		};

		o = ss.option(form.Value, 'label', _('Label'));

		o = ss.option(form.Value, 'server', _('Address'));
		o.datatype = 'host';
		o.rmempty = false;

		o = ss.option(form.Value, 'server_port', _('Port'));
		o.datatype = 'port';
		o.default = '443';

		o = ss.option(form.ListValue, 'protocol', _('Protocol'));
		[ 'vless', 'vmess', 'trojan', 'shadowsocks', 'hysteria2', 'tuic' ].forEach(function(v) { o.value(v); });
		o.default = 'vless';

		o = ss.option(form.Value, 'uuid', _('UUID'));
		o.password = true;
		o.modalonly = true;

		o = ss.option(form.Value, 'flow', _('Flow'));
		o.default = 'xtls-rprx-vision';
		o.modalonly = true;

		o = ss.option(form.Flag, 'reality', _('Reality'));
		o.default = '1';

		o = ss.option(form.Flag, 'tls', _('TLS'));
		o.default = '1';
		o.modalonly = true;

		o = ss.option(form.Value, 'sni', _('SNI / Server name'));
		o.modalonly = true;

		o = ss.option(form.Value, 'public_key', _('Reality public key'));
		o.modalonly = true;

		o = ss.option(form.Value, 'short_id', _('Reality short ID'));
		o.modalonly = true;

		o = ss.option(form.Value, 'password', _('Password'));
		o.password = true;
		o.modalonly = true;

		o = ss.option(form.Value, 'method', _('Shadowsocks method'));
		o.modalonly = true;

		o = ss.option(form.ListValue, 'fingerprint', _('uTLS fingerprint'));
		[ 'chrome', 'firefox', 'safari', 'ios', 'edge', 'random' ].forEach(function(v) { o.value(v); });
		o.default = 'chrome';
		o.modalonly = true;

		o = ss.option(form.ListValue, 'network', _('Transport'));
		[ 'tcp', 'ws', 'grpc', 'http', 'httpupgrade' ].forEach(function(v) { o.value(v); });
		o.default = 'tcp';
		o.modalonly = true;

		o = ss.option(form.Value, 'ws_path', _('Path'));
		o.modalonly = true;
		o.depends('network', 'ws');
		o.depends('network', 'http');
		o.depends('network', 'httpupgrade');

		o = ss.option(form.Value, 'ws_host', _('Host header'));
		o.modalonly = true;
		o.depends('network', 'ws');
		o.depends('network', 'httpupgrade');

		o = ss.option(form.Value, 'grpc_service_name', _('gRPC service name'));
		o.modalonly = true;
		o.depends('network', 'grpc');

		return m.render().then(function(mapNode) {
			var detail = self.buildDetail(container, selected, selPool, isSub, m);

			/* Insert the per-pool detail controls right above the servers table. */
			var serversSec = mapNode.querySelector('[id="cbi-' + CFG + '-server"]');
			if (!serversSec) {
				var secs = mapNode.querySelectorAll('.cbi-section');
				serversSec = secs.length ? secs[secs.length - 1] : null;
			}
			if (serversSec && serversSec.parentNode)
				serversSec.parentNode.insertBefore(detail, serversSec);
			else
				mapNode.appendChild(detail);

			dom.content(container, mapNode);
			return container;
		});
	},

	/* The control block shown above the servers table for the selected pool:
	 * a pool picker, plus (subscription → status + Refresh) or (custom → import box). */
	buildDetail: function(container, selected, selPool, isSub, m) {
		var self = this;

		if (!selected) {
			return E('div', { 'class': 'cbi-section' }, [
				E('em', {}, _('Create a pool above (click “Add”) and Save, then select it here to manage its servers.'))
			]);
		}

		/* Pool picker — choose which pool's servers to view/manage below. */
		var sel = E('select', { 'class': 'cbi-input-select' });
		uci.sections(CFG, 'pool', function(p) {
			sel.appendChild(E('option', { 'value': p['.name'] },
				poolLabel(p) + ' (' + (p.type || 'custom') + ')'));
		});
		sel.value = selected;
		sel.addEventListener('change', function() {
			location.hash = '#pool=' + encodeURIComponent(sel.value);
			self.drawInto(container);
		});
		var picker = E('div', { 'style': 'margin:.2em 0 .9em;display:flex;align-items:center;gap:.5em;flex-wrap:wrap' }, [
			E('label', { 'style': 'font-weight:bold' }, _('Show servers for pool:')),
			sel
		]);

		var body;
		if (isSub) {
			var count = poolServerCount(selected);
			var lu    = selPool.sub_last_update;
			var when  = lu ? new Date(lu * 1000).toLocaleString() : _('never');
			var err   = selPool.sub_last_error;

			var refreshBtn = E('button', {
				'class': 'cbi-button cbi-button-action',
				'click': ui.createHandlerFn(self, function() {
					ui.showModal(_('Refreshing'), [ E('p', { 'class': 'spinning' }, _('Fetching subscription…')) ]);
					return persistThen(m, function() { return api.poolRefresh(selected); }).then(function(res) {
						ui.hideModal();
						if (!res || res.ok === false) {
							ui.addNotification(null, E('p', {}, (res && res.error) || _('Refresh failed')), 'danger');
							return;
						}
						ui.addNotification(null, E('p', {}, _('Refreshed: %d server(s).').format(res.added || 0)), 'info');
						window.location.reload();
					}).catch(function(e) {
						ui.hideModal();
						ui.addNotification(null, E('p', {}, '' + e), 'danger');
					});
				})
			}, _('Refresh now'));

			body = [
				E('div', { 'style': 'display:flex;align-items:center;gap:1em;flex-wrap:wrap' }, [
					refreshBtn,
					E('span', {}, [
						E('strong', {}, _('%d server(s)').format(count)),
						' · ', _('last refreshed: '), when
					])
				]),
				err ? E('p', { 'class': 'alert-message warning', 'style': 'margin-top:.5em' }, err) : E('span'),
				selPool.sub_url ? E('p', { 'style': 'margin-top:.5em;opacity:.7;word-break:break-all' },
					[ _('Source: '), selPool.sub_url ]) : E('span')
			];
		}
		else {
			var ta = E('textarea', {
				'class': 'cbi-input-textarea',
				'rows': 4,
				'style': 'width:100%',
				'placeholder': _('Paste a vless:// link, several links (one per line), or a subscription URL (https://…)')
			});

			var importBtn = E('button', {
				'class': 'cbi-button cbi-button-action',
				'click': ui.createHandlerFn(self, function() {
					var val = (ta.value || '').trim();
					if (!val) return;
					ui.showModal(_('Importing'), [ E('p', { 'class': 'spinning' }, _('Fetching and parsing…')) ]);
					return persistThen(m, function() { return api.poolImport(selected, val); }).then(function(res) {
						ui.hideModal();
						if (!res || res.ok === false) {
							ui.addNotification(null, E('p', {}, (res && res.error) || _('Import failed')), 'danger');
							return;
						}
						ui.addNotification(null, E('p', {}, _('Imported %d server(s).').format(res.added || 0)), 'info');
						window.location.reload();
					}).catch(function(e) {
						ui.hideModal();
						ui.addNotification(null, E('p', {}, '' + e), 'danger');
					});
				})
			}, _('Import'));

			body = [
				E('h4', { 'style': 'margin:0 0 .4em' }, _('Add servers by link')),
				ta,
				E('div', { 'style': 'margin-top:6px' }, [ importBtn ])
			];
		}

		return E('div', { 'class': 'cbi-section' }, [ picker ].concat(body));
	}
});
