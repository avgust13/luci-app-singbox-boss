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

		m = new form.Map('singbox-boss', _('DNS Settings'),
			_('sing-box resolves client DNS so queries do not leak past the chain. When "Block IPv6" is on (Chain Builder), the strategy is forced to IPv4-only regardless of the setting below.'));

		s = m.section(form.NamedSection, 'dns', 'dns', _('DNS'));
		s.anonymous = true;

		o = s.option(form.Flag, 'enabled', _('Enable sing-box DNS'));
		o.default = '1';
		o.rmempty = false;

		o = s.option(form.Value, 'remote', _('Remote DNS (through chain)'),
			_('Resolved via the proxy chain. DoH/DoT/UDP, e.g. https://1.1.1.1/dns-query'));
		o.default = 'https://1.1.1.1/dns-query';

		o = s.option(form.Value, 'direct', _('Direct DNS (bypass)'),
			_('Used to resolve the proxy server hostnames directly (avoids a resolution loop). e.g. 223.5.5.5'));
		o.default = '223.5.5.5';

		o = s.option(form.ListValue, 'strategy', _('DNS strategy'));
		o.value('ipv4_only', _('IPv4 only (recommended)'));
		o.value('prefer_ipv4', 'prefer_ipv4');
		o.value('prefer_ipv6', 'prefer_ipv6');
		o.value('ipv6_only', 'ipv6_only');
		o.default = 'ipv4_only';

		o = s.option(form.Flag, 'prevent_leak', _('Prevent DNS leak'));
		o.default = '1';

		o = s.option(form.Flag, 'fakeip', _('Fake-IP mode (experimental)'),
			_('Faster rule matching. May need adjustment depending on the installed sing-box version.'));
		o.default = '0';

		return m.render();
	}
});
