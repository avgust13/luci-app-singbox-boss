'use strict';
'require view';
'require form';
'require uci';

return view.extend({
	load: function() {
		return uci.load('singbox-boss');
	},

	render: function() {
		var m, s, o;

		m = new form.Map('singbox-boss', _('Chain Builder'),
			_('Select how client traffic is routed. The target setup is the Full chain: client → MT3000 → BlancVPN → VLESS/Reality → Internet.'));

		s = m.section(form.NamedSection, 'main', 'singbox-boss', _('Mode'));
		s.anonymous = true;

		o = s.option(form.Flag, 'enabled', _('Enable chain'),
			_('When disabled, applying the configuration stops sing-box.'));
		o.rmempty = false;

		o = s.option(form.ListValue, 'mode', _('Routing mode'));
		o.value('direct', _('DIRECT — client → Internet'));
		o.value('blancvpn', _('BlancVPN only — client → BlancVPN → Internet'));
		o.value('vless', _('VLESS/Reality only — client → VLESS → Internet'));
		o.value('full_chain', _('Full chain — client → BlancVPN → VLESS → Internet'));
		o.default = 'full_chain';

		o = s.option(form.ListValue, 'active_server', _('Active VLESS/Reality server'),
			_('Used in "VLESS/Reality only" and "Full chain" modes.'));
		o.depends('mode', 'vless');
		o.depends('mode', 'full_chain');
		var has = false;
		uci.sections('singbox-boss', 'server', function(sec) {
			o.value(sec['.name'], sec.label || sec.server || sec['.name']);
			has = true;
		});
		if (!has)
			o.value('', _('— no servers defined yet —'));

		o = s.option(form.Flag, 'block_ipv6', _('Block IPv6'),
			_('Drop IPv6 and force IPv4-only DNS to prevent leaks (recommended).'));
		o.default = '1';
		o.rmempty = false;

		o = s.option(form.ListValue, 'log_level', _('Log level'));
		[ 'trace', 'debug', 'info', 'warn', 'error', 'fatal', 'panic' ].forEach(function(l) { o.value(l); });
		o.default = 'info';

		return m.render();
	}
});
