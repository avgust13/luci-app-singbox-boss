'use strict';
'require view';
'require poll';
'require dom';
'require singbox-boss.api as api';

return view.extend({
	load: function() {
		return api.logs(300).catch(function() { return { log: '' }; });
	},

	render: function(res) {
		var pre = E('pre', {
			'style': 'white-space:pre-wrap;max-height:60vh;overflow:auto;padding:8px;border:1px solid #ccc;border-radius:3px'
		}, (res && res.log) || _('No log output.'));

		function refresh() {
			return api.logs(300).then(function(r) {
				dom.content(pre, (r && r.log) || _('No log output.'));
				pre.scrollTop = pre.scrollHeight;
			});
		}

		poll.add(refresh, 5);

		var btn = E('button', { 'class': 'cbi-button cbi-button-action', 'click': refresh }, _('Refresh now'));

		return E('div', {}, [
			E('h2', {}, _('Logs')),
			E('p', { 'class': 'cbi-section-descr' },
				_('Output of "logread -e sing-box": service start/stop, config validation errors, connection / DNS / outbound errors.')),
			E('div', { 'style': 'margin-bottom:6px' }, [ btn ]),
			pre
		]);
	},

	handleSave: null,
	handleSaveApply: null,
	handleReset: null
});
