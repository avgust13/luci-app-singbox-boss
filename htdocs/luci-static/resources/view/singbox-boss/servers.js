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

		m = new form.Map('singbox-boss', _('VLESS / Reality servers'),
			_('The second hop. Add one or more servers, then choose the active one in the Chain Builder.'));

		s = m.section(form.GridSection, 'server', _('Servers'));
		s.addremove = true;
		s.anonymous = true;
		s.sortable = true;
		s.nodescriptions = true;

		o = s.option(form.Value, 'label', _('Label'));

		o = s.option(form.Value, 'server', _('Address'));
		o.datatype = 'host';
		o.rmempty = false;

		o = s.option(form.Value, 'server_port', _('Port'));
		o.datatype = 'port';
		o.default = '443';

		o = s.option(form.Value, 'uuid', _('UUID'));
		o.password = true;
		o.modalonly = true;
		o.rmempty = false;

		o = s.option(form.Value, 'flow', _('Flow'));
		o.modalonly = true;
		o.default = 'xtls-rprx-vision';

		o = s.option(form.Flag, 'reality', _('Reality'));
		o.default = '1';

		o = s.option(form.Flag, 'tls', _('TLS'));
		o.modalonly = true;
		o.default = '1';

		o = s.option(form.Value, 'sni', _('SNI / Server name'));
		o.modalonly = true;

		o = s.option(form.Value, 'public_key', _('Reality public key'));
		o.modalonly = true;

		o = s.option(form.Value, 'short_id', _('Reality short ID'));
		o.modalonly = true;

		o = s.option(form.ListValue, 'fingerprint', _('uTLS fingerprint'));
		[ 'chrome', 'firefox', 'safari', 'ios', 'edge', 'random' ].forEach(function(v) { o.value(v); });
		o.default = 'chrome';
		o.modalonly = true;

		o = s.option(form.ListValue, 'network', _('Transport'));
		[ 'tcp', 'ws', 'grpc', 'http', 'httpupgrade' ].forEach(function(v) { o.value(v); });
		o.default = 'tcp';
		o.modalonly = true;

		o = s.option(form.Value, 'ws_path', _('Path'));
		o.modalonly = true;
		o.depends('network', 'ws');
		o.depends('network', 'http');
		o.depends('network', 'httpupgrade');

		o = s.option(form.Value, 'ws_host', _('Host header'));
		o.modalonly = true;
		o.depends('network', 'ws');
		o.depends('network', 'httpupgrade');

		o = s.option(form.Value, 'grpc_service_name', _('gRPC service name'));
		o.modalonly = true;
		o.depends('network', 'grpc');

		/* --- import box --- */
		var ta = E('textarea', {
			'class': 'cbi-input-textarea',
			'rows': 4,
			'style': 'width:100%',
			'placeholder': _('Paste a vless:// link, several links (one per line), or a subscription URL (https://…)')
		});

		var importBtn = E('button', { 'class': 'cbi-button cbi-button-action', 'click': function() {
			var val = (ta.value || '').trim();
			if (!val) return;
			ui.showModal(_('Importing'), [ E('p', { 'class': 'spinning' }, _('Fetching and parsing…')) ]);
			api.importSub(val).then(function(res) {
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
		} }, _('Import'));

		var importBox = E('div', { 'class': 'cbi-section' }, [
			E('h3', {}, _('Import from link / subscription')),
			ta,
			E('div', { 'style': 'margin-top:6px' }, [ importBtn ])
		]);

		return m.render().then(function(mapNode) {
			return E('div', {}, [ importBox, mapNode ]);
		});
	}
});
