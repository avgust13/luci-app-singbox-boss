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

		m = new form.Map('singbox-boss', _('Rules Editor'),
			_('Per-domain routing. LAN / private addresses always go DIRECT; everything not matched here goes through the full chain (or DIRECT when the chain is empty).'));

		s = m.section(form.TypedSection, 'rule', _('Domain rules'));
		s.addremove = true;
		s.anonymous = true;

		o = s.option(form.Flag, 'enabled', _('Enabled'));
		o.default = '1';

		o = s.option(form.Value, 'label', _('Label'));

		o = s.option(form.DynamicList, 'domain', _('Domain suffixes'),
			_('Match these domain suffixes, e.g. netflix.com, googlevideo.com'));

		o = s.option(form.ListValue, 'action', _('Action'));
		o.value('chain', _('Through full chain (exit hop)'));
		o.value('first_hop', _('Through first hop only'));
		o.value('direct', _('Direct'));
		o.value('block', _('Block'));
		o.default = 'chain';

		return m.render();
	}
});
