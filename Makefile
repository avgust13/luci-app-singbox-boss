# SPDX-License-Identifier: GPL-2.0-only
#
# luci-app-singbox-boss
# LuCI app to manage a sing-box proxy chain (BlancVPN -> VLESS/Reality)
# on GL.iNet MT3000 / OpenWrt 24.x.

include $(TOPDIR)/rules.mk

LUCI_TITLE:=Manage a sing-box proxy chain (BlancVPN -> VLESS/Reality) with kill switch and safe rollback
LUCI_PKGARCH:=all
LUCI_DEPENDS:= \
	+sing-box \
	+firewall4 \
	+kmod-tun \
	+rpcd-mod-ucode \
	+ucode-mod-fs \
	+ucode-mod-uci \
	+ucode-mod-ubus

PKG_NAME:=luci-app-singbox-boss
PKG_VERSION:=0.1.0
PKG_RELEASE:=1
PKG_LICENSE:=GPL-2.0-only
PKG_MAINTAINER:=singbox-boss

define Package/luci-app-singbox-boss/conffiles
/etc/config/singbox-boss
endef

include $(TOPDIR)/feeds/luci/luci.mk

# call BuildPackage - OpenWrt buildroot signature
