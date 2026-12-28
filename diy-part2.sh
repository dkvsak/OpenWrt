#!/bin/bash

set -euo pipefail

sed -i 's/--set=llvm\.download-ci-llvm=false/--set=llvm.download-ci-llvm=true/' tools/rust/Makefile

# Upstream PR #30 (c862f19): prepare locked crates before the core's offline build.
git -C feeds/quickfile apply "$GITHUB_WORKSPACE/patches/quickfile-core-rust.patch"
# git clone https://github.com/jerrykuku/luci-theme-argon.git package/luci-theme-argon
