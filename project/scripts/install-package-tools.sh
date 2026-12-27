#!/usr/bin/env bash
set -euo pipefail

prefix="$(brew --prefix)"
if [[ -L "$prefix/bin/openssl" ]]; then
    case "$(readlink "$prefix/bin/openssl")" in
        */openssl@1.1/*) brew unlink openssl@1.1 ;;
    esac
fi
HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1 brew install ldid dpkg make
command -v ldid dpkg-deb gmake
