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

		m = new form.Map('singbox-boss', _('BlancVPN — first hop'),
			_('The first proxy hop. In Full chain mode the VLESS/Reality server is dialed through this outbound (sing-box "detour"). Pick the protocol BlancVPN gave you.'));

		s = m.section(form.NamedSection, 'blancvpn', 'blancvpn', _('Outbound'));
		s.anonymous = true;

		o = s.option(form.Flag, 'enabled', _('Enabled'));
		o.rmempty = false;

		o = s.option(form.ListValue, 'protocol', _('Protocol'));
		o.value('vless', 'VLESS');
		o.value('shadowsocks', 'Shadowsocks');
		o.value('vmess', 'VMess');
		o.value('trojan', 'Trojan');
		o.value('hysteria2', 'Hysteria2');
		o.value('tuic', 'TUIC');
		o.default = 'vless';

		o = s.option(form.Value, 'server', _('Server address'));
		o.datatype = 'host';
		o.rmempty = false;

		o = s.option(form.Value, 'server_port', _('Server port'));
		o.datatype = 'port';
		o.default = '443';
		o.rmempty = false;

		/* credentials */
		o = s.option(form.Value, 'uuid', _('UUID'));
		o.password = true;
		o.depends('protocol', 'vless');
		o.depends('protocol', 'vmess');
		o.depends('protocol', 'tuic');

		o = s.option(form.Value, 'password', _('Password'));
		o.password = true;
		o.depends('protocol', 'shadowsocks');
		o.depends('protocol', 'trojan');
		o.depends('protocol', 'hysteria2');
		o.depends('protocol', 'tuic');

		o = s.option(form.Value, 'method', _('Encryption method'),
			_('e.g. 2022-blake3-aes-128-gcm, aes-256-gcm, chacha20-ietf-poly1305'));
		o.depends('protocol', 'shadowsocks');

		o = s.option(form.Value, 'flow', _('Flow'),
			_('Usually empty, or xtls-rprx-vision for VLESS Reality.'));
		o.depends('protocol', 'vless');

		o = s.option(form.Value, 'alter_id', _('Alter ID'));
		o.datatype = 'uinteger';
		o.default = '0';
		o.depends('protocol', 'vmess');

		o = s.option(form.ListValue, 'security', _('VMess security'));
		[ 'auto', 'aes-128-gcm', 'chacha20-poly1305', 'none' ].forEach(function(v) { o.value(v); });
		o.default = 'auto';
		o.depends('protocol', 'vmess');

		o = s.option(form.ListValue, 'congestion_control', _('Congestion control'));
		[ 'bbr', 'cubic', 'new_reno' ].forEach(function(v) { o.value(v); });
		o.default = 'bbr';
		o.depends('protocol', 'tuic');

		o = s.option(form.Value, 'up_mbps', _('Up Mbps'));
		o.datatype = 'uinteger';
		o.depends('protocol', 'hysteria2');
		o = s.option(form.Value, 'down_mbps', _('Down Mbps'));
		o.datatype = 'uinteger';
		o.depends('protocol', 'hysteria2');
		o = s.option(form.Value, 'obfs_password', _('Obfs password (salamander)'));
		o.password = true;
		o.depends('protocol', 'hysteria2');

		/* TLS / Reality (vless/vmess/trojan) */
		o = s.option(form.Flag, 'tls', _('Enable TLS'));
		o.depends('protocol', 'vless');
		o.depends('protocol', 'vmess');
		o.depends('protocol', 'trojan');

		o = s.option(form.Flag, 'reality', _('Enable Reality'));
		o.depends('protocol', 'vless');

		o = s.option(form.Value, 'sni', _('SNI / Server name'));
		o.depends('protocol', 'vless');
		o.depends('protocol', 'vmess');
		o.depends('protocol', 'trojan');
		o.depends('protocol', 'hysteria2');
		o.depends('protocol', 'tuic');

		o = s.option(form.Value, 'public_key', _('Reality public key'));
		o.depends('reality', '1');

		o = s.option(form.Value, 'short_id', _('Reality short ID'));
		o.depends('reality', '1');

		o = s.option(form.ListValue, 'fingerprint', _('uTLS fingerprint'));
		[ 'chrome', 'firefox', 'safari', 'ios', 'edge', 'random' ].forEach(function(v) { o.value(v); });
		o.value('', _('(none)'));
		o.depends('protocol', 'vless');
		o.depends('protocol', 'vmess');
		o.depends('protocol', 'trojan');

		o = s.option(form.Flag, 'insecure', _('Allow insecure TLS'),
			_('Skip certificate verification. Use only if required.'));
		o.depends('protocol', 'trojan');
		o.depends('protocol', 'hysteria2');
		o.depends('protocol', 'tuic');

		/* transport (vless/vmess/trojan) */
		o = s.option(form.ListValue, 'network', _('Transport'));
		[ 'tcp', 'ws', 'grpc', 'http', 'httpupgrade' ].forEach(function(v) { o.value(v); });
		o.default = 'tcp';
		o.depends('protocol', 'vless');
		o.depends('protocol', 'vmess');
		o.depends('protocol', 'trojan');

		o = s.option(form.Value, 'ws_path', _('Path'));
		o.depends('network', 'ws');
		o.depends('network', 'http');
		o.depends('network', 'httpupgrade');

		o = s.option(form.Value, 'ws_host', _('Host header'));
		o.depends('network', 'ws');
		o.depends('network', 'httpupgrade');

		o = s.option(form.Value, 'grpc_service_name', _('gRPC service name'));
		o.depends('network', 'grpc');

		return m.render();
	}
});
