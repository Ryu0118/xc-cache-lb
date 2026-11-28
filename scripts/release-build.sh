#!/bin/sh
# Builds the two standalone macOS binaries a release ships: dist/xcslot-darwin-arm64 and dist/xcslot-darwin-x64.
set -eu

SOURCE_ROOT=$(git rev-parse --show-toplevel)
cd "$SOURCE_ROOT"
rm -rf dist
mkdir -p dist

build() {
    arch=$1
    name=$2
    swift build -c release --arch "$arch" --product xcslot
    cp "$(swift build -c release --arch "$arch" --show-bin-path)/xcslot" "dist/$name"
}

build arm64 xcslot-darwin-arm64
build x86_64 xcslot-darwin-x64
