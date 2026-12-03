#!/usr/bin/env bash
set -euo pipefail
dest=$1
mkdir -p "$dest"
for bin in sgdisk mkfs.fat mke2fs; do
    executable=$(command -v "$bin")
    install -m 0755 "$executable" "$dest/$bin"
    while read -r lib; do
        install -m 0755 "$lib" "$dest/${lib##*/}"
    done < <(ldd "$executable" | awk '$2=="=>" && $3 ~ /^\// {print $3} $1 ~ /^\// {print $1}')
done
install -m 0644 /etc/mke2fs.conf "$dest/"
for bin in sgdisk mkfs.fat mke2fs; do
    "$dest/ld-linux-x86-64.so.2" --library-path "$dest" --list "$dest/$bin" >/dev/null
done
