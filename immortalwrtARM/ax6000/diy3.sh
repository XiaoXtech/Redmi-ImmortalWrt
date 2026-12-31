#!/bin/bash
# 

# rm -rf openwrt/feeds/packages/net/smartdns
rm -rf openwrt/feeds/luci/applications/luci-app-smartdns
# git clone https://github.com/smartdns/smartdns openwrt/feeds/packages/net/smartdns
git clone https://github.com/smartdns/luci-app-smartdns openwrt/feeds/luci/applications/luci-app-smartdns
