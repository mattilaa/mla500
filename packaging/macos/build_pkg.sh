#!/bin/bash
# Builds the macOS installer from a finished build:
#
#   cmake -S . -B build -G Ninja && cmake --build build
#   packaging/macos/build_pkg.sh [BUILD_DIR] [OUTPUT_DIR]      (default: build build/release)
#
# It installs into /usr/local: the programs in bin and the documentation in share/doc/mla500.
# Kickstart ROMs and games are never included: only the files named here are.
#
# Environment, both optional:
#   MLA500_CODESIGN_IDENTITY    "Developer ID Application: ..." signs the programs for notarization
#   MLA500_INSTALLER_IDENTITY   "Developer ID Installer: ..." signs the package
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
build=$(cd "${1:-$root/build}" && pwd)
mkdir -p "${2:-$build/release}"
out=$(cd "${2:-$build/release}" && pwd)
die() { echo "build_pkg.sh: $*" >&2; exit 1; }

version=$(cat "$root/version.txt")
[ "$("$build/mla500" --version)" = "mla500 $version" ] || die "$build/mla500 is not version $version: build it again"

work=$(mktemp -d "${TMPDIR:-/tmp}/mla500-pkg.XXXXXX")
trap 'rm -rf "$work"' EXIT
stage=$work/stage
programs=(mla500 mla500cli mla500launcher)
mkdir -p "$stage/bin" "$stage/share/doc/mla500" "$work/pkgs" "$work/resources"

for name in "${programs[@]}"; do
    install -m 755 "$build/$name" "$stage/bin/$name"
done
install -m 644 "$root/README.md" "$root/LICENSE" "$root/THIRD_PARTY_NOTICES.md" "$stage/share/doc/mla500/"
"$root/scripts/update_licenses.sh" --check > /dev/null
install -d "$stage/share/doc/mla500/licenses"
install -m 644 "$root"/licenses/*.txt "$stage/share/doc/mla500/licenses/"

# Other Macs have only the system's libraries.
for file in "$stage"/bin/*; do
    foreign=$(otool -L "$file" | tail -n +2 | awk '{ print $1 }' | grep -vE '^(/usr/lib/|/System/Library/)' || true)
    [ -z "$foreign" ] || die "$(basename "$file") needs $foreign"
    # Changed programs need a new signature.
    if [ -n "${MLA500_CODESIGN_IDENTITY:-}" ]; then
        codesign --force --options runtime --timestamp --sign "$MLA500_CODESIGN_IDENTITY" "$file"
    else
        codesign --force --sign - "$file" 2>/dev/null
    fi
done

# The oldest macOS that runs every part.
macos=$(for file in "$stage"/bin/*; do vtool -show-build "$file"; done | awk '$1 == "minos" { print $2 }' | sort -V | tail -1)
[ -n "$macos" ] || die "the macOS version of the programs is unknown"

# Extended attributes would become ._ files in the package.
ditto --norsrc --noextattr --noqtn --noacl "$stage" "$work/payload"
pkgbuild --quiet --root "$work/payload" --identifier com.github.mattilaa.mla500 --version "$version" \
    --install-location /usr/local "$work/pkgs/mla500.pkg"
fill() { sed -e "s|@VERSION@|$version|g" -e "s|@MACOS@|$macos|g" "$here/$1"; }
fill distribution.xml.in > "$work/distribution.xml"
fill welcome.html > "$work/resources/welcome.html"
fill conclusion.html > "$work/resources/conclusion.html"
{
    cat "$root/LICENSE"
    printf '\n\nmla500 contains parts of these projects, under their own licences.\n'
    for text in "$root"/licenses/*.txt; do
        printf '\n\n======== %s ========\n\n' "$(basename "$text" .txt)"
        cat "$text"
    done
} > "$work/resources/LICENSE.txt"

package=$out/mla500-$version-macos-arm64.pkg
sign=()
[ -n "${MLA500_INSTALLER_IDENTITY:-}" ] && sign=(--sign "$MLA500_INSTALLER_IDENTITY")
rm -f "$package"
productbuild --quiet --distribution "$work/distribution.xml" --resources "$work/resources" \
    --package-path "$work/pkgs" ${sign[@]+"${sign[@]}"} "$package"

# Unpack the result and start the programs from there.
pkgutil --expand-full "$package" "$work/check"
payload=$work/check/mla500.pkg/Payload
files=$(cd "$payload" && find . -type f | sort)
expected="./bin/mla500
./bin/mla500cli
./bin/mla500launcher
./share/doc/mla500/LICENSE
./share/doc/mla500/README.md
./share/doc/mla500/THIRD_PARTY_NOTICES.md
$(cd "$root" && find licenses -name '*.txt' | sed 's|^|./share/doc/mla500/|' | sort)"
expected=$(sort <<< "$expected")
[ "$files" = "$expected" ] || die "unexpected files in the package: $files"
[ "$("$payload/bin/mla500" --version)" = "mla500 $version" ] || die "the packaged mla500 does not start"
"$payload/bin/mla500cli" --help > /dev/null || die "the packaged mla500cli does not start"
"$payload/bin/mla500launcher" --print | grep -q "/bin/mla500 " || die "the packaged launcher does not find mla500"
echo "$package ($(du -h "$package" | cut -f1 | tr -d ' '), macOS $macos or later)"
