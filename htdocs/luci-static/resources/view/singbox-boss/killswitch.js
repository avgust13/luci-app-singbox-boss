'use strict';
'require view';
'require form';
'require uci';
'require ui';
'require singbox-boss.api as api';

return view.extend({
	load: function() {
		return uci.load('singbox-boss');
	},

	render: function() {
		var m, s, o;

		m = new form.Map('singbox-boss', _('Kill Switch'),
			_('Blocks direct LAN→WAN traffic so nothing leaks when the chain is down. Router admin, DHCP and LAN-local traffic stay allowed. Settings take effect on the next Apply, or use the buttons below for immediate effect.'));

		s = m.section(form.NamedSection, 'main', 'singbox-boss', _('Kill switch'));
		s.anonymous = true;

		o = s.option(form.Flag, 'killswitch', _('Enable kill switch'));
		o.rmempty = false;

		o = s.option(form.Value, 'lan_device', _('LAN bridge device'),
			_('The interface your clients are on. Default br-lan.'));
		o.default = 'br-lan';
		o.placeholder = 'br-lan';

		o = s.option(form.Value, 'tun_name', _('TUN interface'));
		o.default = 'singbox0';
		o.placeholder = 'singbox0';

		o = s.option(form.Flag, 'allow_ssh_lan', _('Allow SSH from LAN'),
			_('Informational: SSH / LuCI from the LAN use the router input path and are always allowed.'));
		o.default = '1';

		var enableBtn = E('button', { 'class': 'cbi-button cbi-button-apply', 'click': function() {
			ui.showModal(_('Applying kill switch'), [ E('p', { 'class': 'spinning' }, _('Updating firewall…')) ]);
			api.ksEnable().then(function(r) {
				ui.hideModal();
				if (!r || r.ok === false)
					ui.addNotification(null, E('p', {}, (r && r.error) || _('Failed')), 'danger');
				else
					ui.addNotification(null, E('p', {}, _('Kill switch enabled.')), 'info');
			}).catch(function(e) { ui.hideModal(); ui.addNotification(null, E('p', {}, '' + e), 'danger'); });
		} }, _('Enable now'));

		var disableBtn = E('button', { 'class': 'cbi-button cbi-button-reset', 'click': function() {
			ui.showModal(_('Removing kill switch'), [ E('p', { 'class': 'spinning' }, _('Updating firewall…')) ]);
			api.ksDisable().then(function() {
				ui.hideModal();
				ui.addNotification(null, E('p', {}, _('Kill switch disabled.')), 'info');
			}).catch(function(e) { ui.hideModal(); ui.addNotification(null, E('p', {}, '' + e), 'danger'); });
		} }, _('Disable now'));

		var box = E('div', { 'class': 'cbi-section' }, [
			E('h3', {}, _('Immediate control')),
			E('p', { 'class': 'cbi-section-descr' },
				_('These apply firewall changes right away. The firewall ruleset is dry-run checked first ("fw4 check"); if the check fails, the rule is not installed.')),
			E('div', { 'style': 'display:flex;gap:6px' }, [ enableBtn, disableBtn ])
		]);

		return m.render().then(function(node) { return E('div', {}, [ node, box ]); });
	}
});
