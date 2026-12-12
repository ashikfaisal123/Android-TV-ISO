#!/bin/sh
# Publish the additional image only after copying and checking its boot files.
set -eu
payload=${1:?verified payload directory required}
disk=${2:?mounted Android installation partition required}
efi=${3:?mounted EFI LineageOS directory required}
renderer=${4:?GRUB renderer required}
target="$disk/AndroidTV-Unrooted"
menu="$efi/grub.cfg"
backup="$efi/grub.cfg.before-unrooted"
files="kernel initrd.img system.img"

[ ! -e "$target" ] && [ ! -L "$target" ] && [ ! -e "$backup" ] && [ ! -L "$backup" ] || exit 1
[ -s "$menu" ] && [ -s "$payload/SHA256SUMS" ] || exit 1
for name in $files; do
    [ -f "$payload/$name" ] && [ -s "$payload/$name" ] && [ ! -L "$payload/$name" ] || exit 1
done

temporary=$(mktemp -d "$disk/.arc-unrooted.XXXXXX")
next=
discard="$temporary"
cleanup() {
    if [ -n "$discard" ]; then
        for name in $files; do rm -f "$discard/$name"; done
        rm -f "$discard"/install-*.id
        rmdir "$discard"
    fi
    [ -z "$next" ] || rm -f "$next"
}
trap cleanup EXIT
next=$(mktemp "$efi/.arc-grub.XXXXXX")

for name in $files; do cp "$payload/$name" "$temporary/$name"; done
(cd "$temporary"; sha256sum -c "$payload/SHA256SUMS")
id=$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')
case "$id" in ''|*[!0123456789abcdef]*) exit 1;; esac
[ "${#id}" -eq 16 ] || exit 1
: > "$temporary/install-$id.id"

mv "$temporary" "$target"
discard="$target"
sh "$renderer" "$disk" "$menu" > "$next"
cp "$menu" "$backup"
sync
if ! mv "$next" "$menu"; then
    rm -f "$backup"
    exit 1
fi
next=
discard=
sync
