#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Refresh due subscription pools. Invoked hourly by cron; the "is it due?"
# decision (per-pool interval) lives in the rpcd backend (pool_refresh_all).
ubus call luci.singbox-boss pool_refresh_all '{}' >/dev/null 2>&1
exit 0
