#!/bin/bash
set -euo pipefail

add_feed() {
    local name="$1"
    local url="$2"
    grep -q "^[[:space:]]*src-git[[:space:]]\+$name[[:space:]]" feeds.conf.default || \
        printf 'src-git %s %s\n' "$name" "$url" >>feeds.conf.default
}

set_config() {
    local symbol="$1"
    sed -i -e "/^CONFIG_${symbol}=.*/d" \
        -e "/^# CONFIG_${symbol} is not set$/d" .config
    printf 'CONFIG_%s=y\n' "$symbol" >>.config
}

unset_config() {
    local symbol="$1"
    sed -i -e "/^CONFIG_${symbol}=.*/d" \
        -e "/^# CONFIG_${symbol} is not set$/d" .config
    printf '# CONFIG_%s is not set\n' "$symbol" >>.config
}

set_config_value() {
    local symbol="$1"
    local value="$2"
    sed -i -e "/^CONFIG_${symbol}=.*/d" \
        -e "/^# CONFIG_${symbol} is not set$/d" .config
    printf 'CONFIG_%s=%s\n' "$symbol" "$value" >>.config
}

clone_custom_package() {
    local repo="$1"
    local branch="$2"
    local directory="$3"
    test -d "$directory" || git clone --depth 1 --branch "$branch" "$repo" "$directory"
}

if [ ! -d feeds/packages ]; then
    add_feed lucky 'https://github.com/gdy666/luci-app-lucky.git;main'
    add_feed easytier 'https://github.com/EasyTier/luci-app-easytier.git;main'
    add_feed quickfile 'https://github.com/sbwml/luci-app-quickfile.git;main'
    add_feed clashoo 'https://github.com/kenzok8/openwrt-clashoo.git;main'
    add_feed istore 'https://github.com/linkease/istore.git;main'
    mkdir -p package/custom
    python3 "$GITHUB_WORKSPACE/scripts/prepare-nexttrace.py" "$PWD"
    clone_custom_package \
        'https://github.com/eamonxg/luci-theme-aurora.git' master \
        package/custom/luci-theme-aurora
    clone_custom_package \
        'https://github.com/eamonxg/luci-app-aurora-config.git' master \
        package/custom/luci-app-aurora-config
    clone_custom_package \
        'https://github.com/sirpdboy/netspeedtest.git' main \
        package/custom/netspeedtest
    git -C package/custom/netspeedtest apply \
        "$GITHUB_WORKSPACE/patches/netspeedtest-speedtest-go.patch"
    clone_custom_package \
        'https://github.com/QiuSimons/luci-app-daeuniverse.git' master \
        package/custom/daeuniverse
    test -f package/custom/daeuniverse/honk/Makefile
    test -f package/custom/daeuniverse/dae/Makefile
    test -f package/custom/daeuniverse/luci-app-daeuniverse/Makefile
    clone_custom_package \
        'https://github.com/sirpdboy/luci-app-partexp.git' main \
        package/custom/luci-app-partexp
    clone_custom_package \
        'https://github.com/svenshi/luci-app-oxidns.git' main \
        package/custom/luci-app-oxidns
    test -f package/custom/luci-app-oxidns/Makefile
    clone_custom_package \
        'https://github.com/anothaDev/luci-theme-vantage.git' main \
        package/custom/luci-theme-vantage
    test -f package/custom/luci-theme-vantage/luci-theme-vantage/Makefile
    test -f package/custom/luci-theme-vantage/luci-app-vantage/Makefile
    clone_custom_package \
        'https://github.com/huladabang/luci-theme-maofan.git' main \
        package/custom/luci-theme-maofan
    test -f package/custom/luci-theme-maofan/packages/luci-theme-maofan/Makefile
    test -f package/custom/luci-theme-maofan/packages/luci-app-maofan/Makefile
    test -f package/custom/luci-theme-maofan/packages/maofan-data/Makefile
    exit 0
fi

install_oxidns_core() {
    local asset_name="oxidns-x86_64-unknown-linux-musl.tar.gz"
    local release_api="https://api.github.com/repos/svenshi/oxidns/releases/latest"
    local download_url="https://github.com/svenshi/oxidns/releases/latest/download/${asset_name}"
    local expected_sha256=""
    local tmp_dir
    tmp_dir="$(mktemp -d)"

    local curl_headers=(-H "Accept: application/vnd.github+json")
    local token="${GITHUB_TOKEN:-${GH_TOKEN:-}}"
    if [ -n "$token" ]; then
        curl_headers+=(-H "Authorization: Bearer ${token}")
    fi

    local release_json=""
    if release_json="$(curl -fsSL "${curl_headers[@]}" "$release_api" 2>/dev/null)"; then
        local api_url api_digest
        api_url="$(printf '%s' "$release_json" | jq -r --arg name "$asset_name" '.assets[] | select(.name == $name) | .browser_download_url' | head -n 1)"
        api_digest="$(printf '%s' "$release_json" | jq -r --arg name "$asset_name" '.assets[] | select(.name == $name) | .digest // empty' | head -n 1)"
        if [ -n "$api_url" ] && [ "$api_url" != "null" ]; then
            download_url="$api_url"
        fi
        case "$api_digest" in
            sha256:*) expected_sha256="${api_digest#sha256:}" ;;
        esac
    fi

    curl -fsSL --retry 3 --retry-delay 2 "$download_url" -o "$tmp_dir/$asset_name"
    if [ -n "$expected_sha256" ]; then
        printf '%s  %s\n' "$expected_sha256" "$tmp_dir/$asset_name" | sha256sum -c -
    fi

    mkdir -p "$tmp_dir/unpack"
    tar -xzf "$tmp_dir/$asset_name" -C "$tmp_dir/unpack"
    test -f "$tmp_dir/unpack/oxidns"
    test -f "$tmp_dir/unpack/config.yaml"
    test -d "$tmp_dir/unpack/webui"

    install -Dm755 "$tmp_dir/unpack/oxidns" files/usr/bin/oxidns
    rm -rf files/usr/share/oxidns/webui
    mkdir -p files/usr/share/oxidns
    cp -a "$tmp_dir/unpack/webui" files/usr/share/oxidns/webui

    if [ ! -f files/etc/oxidns/config.yaml ]; then
        mkdir -p files/etc/oxidns
        awk -v default_listen="0.0.0.0:9199" '
            BEGIN {
                top = "";
                second = "";
                third = "";
                listen_done = 0;
                root_done = 0;
            }
            /^[^[:space:]#][^:]*:/ {
                top = $0;
                sub(/:.*/, "", top);
                second = "";
                third = "";
            }
            top == "api" && /^[[:space:]][[:space:]]http:[[:space:]]*$/ {
                second = "http";
                third = "";
                print;
                next;
            }
            top == "api" && second == "http" && /^[[:space:]][[:space:]][[:space:]][[:space:]]webui:[[:space:]]*$/ {
                third = "webui";
                print;
                next;
            }
            top == "api" && second == "http" && /^[[:space:]][[:space:]][[:space:]][[:space:]]listen:[[:space:]]*/ {
                print "    listen: \"" default_listen "\"";
                listen_done = 1;
                next;
            }
            top == "api" && second == "http" && third == "webui" && /^[[:space:]][[:space:]][[:space:]][[:space:]][[:space:]][[:space:]]root:[[:space:]]*/ {
                print "      root: \"/usr/share/oxidns/webui\"";
                root_done = 1;
                next;
            }
            { print }
            END {
                if (!listen_done || !root_done)
                    exit 42;
            }
        ' "$tmp_dir/unpack/config.yaml" > files/etc/oxidns/config.yaml
        chmod 644 files/etc/oxidns/config.yaml
    fi

    mkdir -p files/lib/upgrade/keep.d
    printf '/etc/oxidns/\n' > files/lib/upgrade/keep.d/oxidns
    chmod 644 files/lib/upgrade/keep.d/oxidns

    rm -rf "$tmp_dir"
}

for symbol in \
    PACKAGE_luci-theme-aurora \
    PACKAGE_luci-app-aurora-config \
    PACKAGE_luci-i18n-aurora-config-zh-cn \
    PACKAGE_luci-theme-vantage \
    PACKAGE_luci-theme-maofan \
    PACKAGE_luci-app-maofan \
    PACKAGE_maofan-data \
    PACKAGE_luci-i18n-vantage-theme-zh-cn \
    PACKAGE_luci-app-vantage \
    PACKAGE_luci-i18n-vantage-zh-cn \
    PACKAGE_luci-app-lucky \
    PACKAGE_luci-i18n-lucky-zh-cn \
    PACKAGE_luci-app-easytier \
    PACKAGE_luci-i18n-easytier-zh-cn \
    PACKAGE_luci-app-quickfile \
    PACKAGE_luci-i18n-quickfile-zh-cn \
    PACKAGE_luci-app-ttyd \
    PACKAGE_luci-i18n-ttyd-zh-cn \
    PACKAGE_luci-app-netspeedtest \
    PACKAGE_luci-i18n-netspeedtest-zh-cn \
    PACKAGE_luci-app-partexp \
    PACKAGE_luci-i18n-partexp-zh-cn \
    PACKAGE_luci-app-oxidns \
    PACKAGE_luci-i18n-oxidns-zh-cn \
    PACKAGE_luci-app-store \
    PACKAGE_xz-utils \
    PACKAGE_nexttrace \
    KERNEL_CGROUPS \
    KERNEL_CGROUP_BPF \
    DAE_USE_KERNEL_BTF \
    HONK_USE_KERNEL_BTF \
    DAEU_WITH_DAE \
    DAEU_WITH_HONK \
    PACKAGE_dae \
    PACKAGE_honk \
    PACKAGE_luci-app-daeuniverse \
    PACKAGE_luci-i18n-daeuniverse-zh-cn \
    PACKAGE_clashoo \
    PACKAGE_luci-app-clashoo \
    PACKAGE_luci-i18n-clashoo-zh-cn; do
    set_config "$symbol"
done

install_oxidns_core

# Include both honk and dae cores with integrated kernel BTF.
# Disable external BTF packages and the archived luci-app-dae package.
for symbol in \
    HONK_USE_VMLINUX_BTF \
    DAE_USE_VMLINUX_BTF \
    PACKAGE_luci-app-dae \
    PACKAGE_luci-i18n-dae-zh-cn; do
    unset_config "$symbol"
done

# Keep the larger x86 rootfs size isolated from upstream .config changes.
set_config_value TARGET_ROOTFS_PARTSIZE 2048
