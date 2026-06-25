# Local LuCI test image: full web UI for luci-app-singbox-boss, no router needed.
#   docker build -f test/Dockerfile -t sbb-luci .
#   docker run -d --name sbb-luci -p 8080:80 sbb-luci
#   open http://localhost:8080   (login: root, empty password)
FROM openwrt/rootfs:x86-64-24.10.7

# LuCI web stack + sing-box + the ucode runtime modules the backend needs.
RUN mkdir -p /var/lock /var/run && \
    opkg update && \
    opkg install \
        luci \
        sing-box \
        rpcd-mod-ucode \
        ucode-mod-fs \
        ucode-mod-uci \
        ucode-mod-ubus && \
    rm -rf /var/opkg-lists

# Install the app (same layout as the .ipk / install.sh).
COPY root/ /
COPY htdocs/luci-static/ /www/luci-static/
COPY test/entrypoint.sh /entrypoint.sh

RUN chmod 0755 /entrypoint.sh /usr/share/rpcd/ucode/luci.singbox-boss && \
    (chmod 0755 /usr/share/singbox-boss/*.sh 2>/dev/null || true) && \
    mkdir -p /etc/sing-box && \
    rm -f /tmp/luci-indexcache /tmp/luci-modulecache/* 2>/dev/null; true

# Container-friendly procd boot: leave eth0 to Docker (don't let netifd bridge it
# into br-lan and drop the Docker IP), and don't let the firewall DROP the
# management interface. procd still provides system/rpcd/ubus that LuCI needs.
RUN printf "config interface 'loopback'\n\toption device 'lo'\n\toption proto 'static'\n\toption ipaddr '127.0.0.1'\n\toption netmask '255.0.0.0'\n" > /etc/config/network && \
    /etc/init.d/firewall disable 2>/dev/null; \
    /etc/init.d/dnsmasq disable 2>/dev/null; \
    /etc/init.d/odhcpd disable 2>/dev/null; true

EXPOSE 80
# Manual service stack (keeps Docker networking); see test/entrypoint.sh.
CMD ["/bin/sh", "/entrypoint.sh"]
