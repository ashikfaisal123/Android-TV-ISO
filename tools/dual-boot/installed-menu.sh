#!/bin/sh
# Render after both payloads have been verified and provisioned. The caller
# supplies the mounted installation partition and installs stdout into GRUB.
set -eu
disk=${1:?mounted Android installation partition required}

installation_id() {
    directory=$disk/$1
    [ -d "$directory" ] && [ ! -L "$directory" ] || return 1
    for name in system.img kernel initrd.img; do
        [ -f "$directory/$name" ] && [ -s "$directory/$name" ] && [ ! -L "$directory/$name" ] || return 1
    done
    set -- "$directory"/install-*.id
    [ "$#" -eq 1 ] && [ -f "$1" ] && [ ! -L "$1" ] || return 1
    id=${1##*/install-}
    id=${id%.id}
    case "$id" in ''|*[!0123456789abcdef]*) return 1;; esac
    [ "${#id}" -eq 16 ] || return 1
    printf '%s\n' "$id"
}

rooted=$(installation_id AndroidTV)
unrooted=$(installation_id AndroidTV-Unrooted)
[ "$rooted" != "$unrooted" ] || exit 1
entry() {
    title=$1 folder=$2 id=$3 policy=$4
    cat <<GRUB
menuentry "Android TV ($title)" --id lineage-$id {
    search --no-floppy --set=root --file /$folder/install-$id.id
    linux /$folder/kernel androidboot.hardware=pc androidboot.selinux=$policy firmware_class.path=/vendor/firmware console=tty0 loglevel=4 printk.devkmsg=on pc.src=$folder pc.id=$id quiet
    initrd /$folder/initrd.img
}
GRUB
}
entry Rooted AndroidTV "$rooted" permissive
entry Unrooted AndroidTV-Unrooted "$unrooted" enforcing
