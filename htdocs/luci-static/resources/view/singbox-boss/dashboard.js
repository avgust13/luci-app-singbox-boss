'use strict';
'require view';
'require ui';
'require poll';
'require dom';
'require singbox-boss.api as api';

function fmtTime(epoch) {
	if (!epoch) return '—';
	try { return new Date(epoch * 1000).toLocaleString(); } catch (e) { return '—'; }
}

function badge(ok, yes, no) {
	return E('span', { 'style': 'font-weight:bold;color:' + (ok ? '#2e7d32' : '#c62828') },
		ok ? (yes || _('Yes')) : (no || _('No')));
}

return view.extend({
	load: function() {
		return api.getStatus().catch(function() { return {}; });
	},

	render: function(st) {
		st = st || {};

		var disp = {
			running:  function(s) { return badge(!!s.running, _('running'), _('stopped')); },
			version:  function(s) { return s.version || '—'; },
			enabled:  function(s) { return badge(!!s.enabled, _('yes'), _('no')); },
			mode:     function(s) { return s.mode || '—'; },
			server:   function(s) { return s.active_server || '—'; },
			ks:       function(s) { return badge(!!s.killswitch, _('on'), _('off')); },
			v6:       function(s) { return s.block_ipv6 ? _('blocked') : _('allowed'); },
			apply:    function(s) { return fmtTime(s.last_apply); },
			ip:       function(s) { return s.last_public_ip || '—'; },
			prev:     function(s) { return s.has_previous ? _('available') : _('none'); }
		};

		function row(label, id, fn) {
			return E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td left', 'width': '33%' }, label),
				E('td', { 'class': 'td left', 'id': id }, fn(st))
			]);
		}

		var table = E('table', { 'class': 'table' }, [
			row(_('Service'), 'sb-running', disp.running),
			row(_('sing-box version'), 'sb-version', disp.version),
			row(_('Chain enabled'), 'sb-enabled', disp.enabled),
			row(_('Active mode'), 'sb-mode', disp.mode),
			row(_('Active server'), 'sb-server', disp.server),
			row(_('Kill switch'), 'sb-ks', disp.ks),
			row(_('Block IPv6'), 'sb-v6', disp.v6),
			row(_('Last apply'), 'sb-apply', disp.apply),
			row(_('Last public IP'), 'sb-ip', disp.ip),
			row(_('Previous config'), 'sb-prev', disp.prev)
		]);

		function update(s) {
			var map = {
				'sb-running': disp.running, 'sb-version': disp.version, 'sb-enabled': disp.enabled,
				'sb-mode': disp.mode, 'sb-server': disp.server, 'sb-ks': disp.ks, 'sb-v6': disp.v6,
				'sb-apply': disp.apply, 'sb-ip': disp.ip, 'sb-prev': disp.prev
			};
			for (var id in map) {
				var el = document.getElementById(id);
				if (el) dom.content(el, map[id](s));
			}
		}

		poll.add(function() { return api.getStatus().then(update); }, 5);

		var busy = false;

		function run(label, fn) {
			if (busy) return;
			busy = true;
			ui.showModal(label, [ E('p', { 'class': 'spinning' }, _('Please wait…')) ]);
			fn().then(function(res) {
				ui.hideModal();
				busy = false;
				if (res && res.ok === false)
					ui.addNotification(null, E('p', {}, res.error || res.output || _('Operation failed')), 'danger');
				else {
					var msg = _('Done');
					if (res && res.output) msg = res.output;
					else if (res && res.public_ip) msg = _('Public IP: ') + res.public_ip;
					ui.addNotification(null, E('p', {}, msg), 'info');
				}
				api.getStatus().then(update);
			}).catch(function(e) {
				ui.hideModal(); busy = false;
				ui.addNotification(null, E('p', {}, _('Error: ') + e), 'danger');
			});
		}

		function showCountdown(res) {
			var remaining = 60;
			var cd = E('strong', {}, '' + remaining);
			var tick = null;
			function stop() { if (tick) { poll.remove(tick); tick = null; } }
			function keep() {
				stop();
				api.confirm().then(function() {
					ui.hideModal();
					ui.addNotification(null, E('p', {}, _('Changes kept.')), 'info');
				});
			}
			ui.showModal(_('Confirm connectivity'), [
				E('p', {}, _('The new configuration is applied and sing-box restarted.')),
				E('p', {}, [ _('Public IP now: '), E('strong', {}, res.public_ip || _('unknown')) ]),
				E('p', {}, [ _('If you do not confirm within '), cd,
					_(' seconds, the previous configuration is restored automatically.') ]),
				E('div', { 'class': 'right' }, [
					E('button', { 'class': 'cbi-button cbi-button-apply', 'click': keep }, _('Keep changes'))
				])
			]);
			tick = poll.add(function() {
				remaining -= 1;
				cd.textContent = '' + remaining;
				if (remaining <= 0) {
					stop();
					ui.hideModal();
					ui.addNotification(null, E('p', {},
						_('No confirmation received — the previous configuration is being restored.')), 'warning');
				}
				return Promise.resolve();
			}, 1);
		}

		function applyChain() {
			if (busy) return;
			busy = true;
			ui.showModal(_('Applying configuration'),
				[ E('p', { 'class': 'spinning' }, _('Validating and restarting…')) ]);
			api.apply().then(function(res) {
				busy = false;
				if (!res || res.ok === false) {
					ui.hideModal();
					ui.addNotification(null, E('p', {}, _('Apply failed at step ') +
						((res && res.step) || '?') + ': ' + ((res && res.error) || '')), 'danger');
					return;
				}
				if (res.armed)
					showCountdown(res);
				else {
					ui.hideModal();
					ui.addNotification(null, E('p', {}, _('Configuration applied.') +
						(res.public_ip ? (' ' + _('Public IP: ') + res.public_ip) : '')), 'info');
				}
				api.getStatus().then(update);
			}).catch(function(e) {
				ui.hideModal(); busy = false;
				ui.addNotification(null, E('p', {}, '' + e), 'danger');
			});
		}

		function btn(label, cls, fn) {
			return E('button', { 'class': 'cbi-button ' + cls, 'click': fn }, label);
		}

		var actions = E('div', { 'style': 'display:flex;flex-wrap:wrap;gap:6px' }, [
			btn(_('Apply chain'), 'cbi-button-apply', applyChain),
			btn(_('Validate'), 'cbi-button-action', function() { run(_('Validating'), api.validate); }),
			btn(_('Restart'), 'cbi-button-action', function() { run(_('Restarting'), api.restart); }),
			btn(_('Start'), 'cbi-button-action', function() { run(_('Starting'), api.start); }),
			btn(_('Stop'), 'cbi-button-reset', function() { run(_('Stopping'), api.stop); }),
			btn(_('Reload'), 'cbi-button-action', function() { run(_('Reloading'), api.reload); }),
			btn(_('Check public IP'), 'cbi-button-action', function() { run(_('Checking'), api.connCheck); }),
			btn(_('Rollback'), 'cbi-button-negative', function() { run(_('Rolling back'), api.rollback); })
		]);

		return E('div', {}, [
			E('h2', {}, _('Sing-Box Boss — Dashboard')),
			E('div', { 'class': 'cbi-section' }, [ E('h3', {}, _('Status')), table ]),
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, _('Service control')),
				actions,
				E('p', { 'class': 'cbi-section-descr' },
					_('“Apply chain” regenerates the sing-box config from your settings, validates it with "sing-box check", restarts the service, and arms a 60-second emergency rollback.'))
			])
		]);
	},

	handleSave: null,
	handleSaveApply: null,
	handleReset: null
});
