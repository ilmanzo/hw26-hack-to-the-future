#!/bin/sh
# Run the game in the Nestopia flatpak (build first: make podman).
cd "$(dirname "$0")" || exit 1
[ -f hacktothefuture.nes ] || { echo "no ROM: run 'make podman' first" >&2; exit 1; }
exec flatpak run ca._0ldsk00l.Nestopia "$PWD/hacktothefuture.nes"
