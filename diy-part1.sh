#!/bin/bash

# Unused Qt packages in the video feed introduce Kconfig dependency cycles.
sed -i '/^[[:space:]]*src-git\(-full\)\?[[:space:]]\+video[[:space:]]/d' feeds.conf.default

# echo 'src-git kixdns https://github.com/JohnsonRan/luci-app-kixdns.git' >> feeds.conf.default
echo 'src-git ddnsgo https://github.com/sirpdboy/luci-app-ddns-go.git' >> feeds.conf.default
