'use strict';
/*
 * Generate a sing-box config from every scenario, writing each to
 * /tmp/sbb-out/<name>.json. Run inside the container: ucode -R test/gen.uc
 */
import { writefile } from 'fs';

const lib       = loadfile('/app/root/usr/share/ucode/singbox-boss/lib.uc')();
const mkCursor  = loadfile('/app/test/mock_uci.uc')();
const scenarios = loadfile('/app/test/scenarios.uc')();

system('mkdir -p /tmp/sbb-out; rm -f /tmp/sbb-out/*.json');

for (let name in keys(scenarios)) {
	let cfg;
	try {
		cfg = lib.generateConfig(mkCursor(scenarios[name]));
	} catch (e) {
		print(`  GENFAIL ${name}: ${e}\n`);
		continue;
	}
	writefile(`/tmp/sbb-out/${name}.json`, lib.toJSON(cfg) + "\n");
	print(`  generated ${name}\n`);
}
