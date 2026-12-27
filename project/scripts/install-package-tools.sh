#!/usr/bin/env bash
set -euo pipefail

prefix="$(brew --prefix)"
if [[ -L "$prefix/bin/openssl" ]]; then
    case "$(readlink "$prefix/bin/openssl")" in
        */openssl@1.1/*) mv "$prefix/bin/openssl" "$RUNNER_TEMP/openssl-1.1-link" ;;
    esac
fi
HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1 brew install ldid dpkg make
for tool in ldid dpkg-deb gmake; do command -v "$tool"; done
