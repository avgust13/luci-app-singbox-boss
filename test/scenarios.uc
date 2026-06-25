'use strict';
/*
 * Test scenarios: each is a full UCI state for generateConfig().
 * Values are syntactically valid dummies so `sing-box check` passes structurally.
 */
const RKEY = 'jNXHt1yRo0vDuchQlIP6Z0ZvjT3KtzVI-T4E7RoLJS0';   /* 32-byte x25519, base64url */
const U0 = '00000000-0000-0000-0000-000000000000';
const U1 = '11111111-1111-1111-1111-111111111111';

function reality(server, uuid) {
	return {
		protocol: 'vless', server: server, server_port: '443', uuid: uuid,
		flow: 'xtls-rprx-vision', reality: '1', tls: '1',
		sni: 'www.microsoft.com', public_key: RKEY, short_id: '0123abcd',
		fingerprint: 'chrome', network: 'tcp'
	};
}

return {
	direct: {
		main: { enabled: '1', block_ipv6: '1', chain: [] }
	},

	single_reality: {
		main: { enabled: '1', block_ipv6: '1', chain: [ 'srv_ex' ] },
		servers: { srv_ex: reality('vless.example.com', U1) }
	},

	full_chain: {
		main: { enabled: '1', block_ipv6: '1', chain: [ 'srv_bv', 'srv_ex' ] },
		dns: { remote: 'https://1.1.1.1/dns-query', direct: '223.5.5.5', strategy: 'ipv4_only' },
		servers: {
			srv_bv: { protocol: 'vless', server: 'blanc.example.com', server_port: '443',
			          uuid: U0, tls: '1', sni: 'blanc.example.com', fingerprint: 'chrome', network: 'tcp' },
			srv_ex: reality('vless.example.com', U1)
		}
	},

	ss_then_reality: {
		main: { enabled: '1', block_ipv6: '1', chain: [ 'srv_ss', 'srv_ex' ] },
		servers: {
			srv_ss: { protocol: 'shadowsocks', server: 'ss.example.com', server_port: '8388',
			          method: 'aes-256-gcm', password: 'secretpass' },
			srv_ex: reality('vless.example.com', U1)
		}
	},

	p_vmess: {
		main: { enabled: '1', block_ipv6: '1', chain: [ 'srv1' ] },
		servers: { srv1: { protocol: 'vmess', server: 'vm.example.com', server_port: '443',
		           uuid: U0, security: 'auto', alter_id: '0', tls: '1', sni: 'vm.example.com',
		           network: 'ws', ws_path: '/ws', ws_host: 'vm.example.com' } }
	},

	p_trojan: {
		main: { enabled: '1', block_ipv6: '1', chain: [ 'srv1' ] },
		servers: { srv1: { protocol: 'trojan', server: 'tj.example.com', server_port: '443',
		           password: 'tjpass', tls: '1', sni: 'tj.example.com', network: 'tcp' } }
	},

	p_hysteria2: {
		main: { enabled: '1', block_ipv6: '1', chain: [ 'srv1' ] },
		servers: { srv1: { protocol: 'hysteria2', server: 'hy.example.com', server_port: '443',
		           password: 'hypass', sni: 'hy.example.com' } }
	},

	p_tuic: {
		main: { enabled: '1', block_ipv6: '1', chain: [ 'srv1' ] },
		servers: { srv1: { protocol: 'tuic', server: 'tu.example.com', server_port: '443',
		           uuid: U0, password: 'tupass', congestion_control: 'bbr', sni: 'tu.example.com' } }
	},

	with_rules: {
		main: { enabled: '1', block_ipv6: '1', chain: [ 'srv_bv', 'srv_ex' ] },
		servers: {
			srv_bv: { protocol: 'vless', server: 'blanc.example.com', server_port: '443',
			          uuid: U0, tls: '1', sni: 'blanc.example.com' },
			srv_ex: reality('vless.example.com', U1)
		},
		rules: [
			{ enabled: '1', action: 'block',     domain: [ 'ads.example', 'tracker.example' ] },
			{ enabled: '1', action: 'direct',    domain: [ 'intranet.example' ] },
			{ enabled: '1', action: 'first_hop', domain: [ 'ru.example' ] },
			{ enabled: '1', action: 'chain',     domain: [ 'netflix.com' ] }
		]
	},

	fakeip: {
		main: { enabled: '1', block_ipv6: '1', chain: [ 'srv_ex' ] },
		dns: { fakeip: '1', remote: 'https://1.1.1.1/dns-query', direct: '223.5.5.5' },
		servers: { srv_ex: reality('vless.example.com', U1) }
	}
};
