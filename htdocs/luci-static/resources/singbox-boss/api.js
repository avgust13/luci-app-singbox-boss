'use strict';
'require baseclass';
'require rpc';

function decl(method, params) {
	return rpc.declare({
		object: 'luci.singbox-boss',
		method: method,
		params: params,
		expect: { }
	});
}

return baseclass.extend({
	getStatus:   decl('get_status'),
	preview:     decl('preview_config'),
	validate:    decl('validate'),
	apply:       decl('apply'),
	confirm:     decl('confirm'),
	rollback:    decl('rollback'),
	start:       decl('service_start'),
	stop:        decl('service_stop'),
	restart:     decl('service_restart'),
	reload:      decl('service_reload'),
	logs:        decl('get_logs', [ 'lines' ]),
	ksEnable:    decl('killswitch_enable'),
	ksDisable:   decl('killswitch_disable'),
	connCheck:   decl('connectivity_check'),
	publicIP:    decl('public_ip'),
	poolImport:  decl('pool_import', [ 'pool', 'input' ]),
	poolRefresh: decl('pool_refresh', [ 'pool' ]),
	generate:    decl('singbox_generate', [ 'type' ])
});
