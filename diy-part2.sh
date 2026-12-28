#!/bin/bash

set -euo pipefail

sed -i 's/--set=llvm\.download-ci-llvm=false/--set=llvm.download-ci-llvm=true/' tools/rust/Makefile

# Official main moved Rust support into include/ and supplies its build dependencies.
sed -i \
    -e '/^PKG_BUILD_DEPENDS:=rust\/host$/d' \
    -e 's|$(TOPDIR)/feeds/packages/lang/rust/rust-package.mk|$(INCLUDE_DIR)/rust-package.mk|' \
    -e 's/$(RUST_ARCH_DEPENDS)/$(RUST_PKG_DEPENDS)/' \
    feeds/quickfile/quickfile/Makefile
# git clone https://github.com/jerrykuku/luci-theme-argon.git package/luci-theme-argon
