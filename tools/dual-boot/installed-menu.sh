#!/bin/sh
# Render after both payloads have been verified and provisioned. The caller
# supplies the mounted installation partition and installs stdout into GRUB.
set -eu
disk=${1:?mounted Android installation partition required}
original=${2:?original installed GRUB configuration required}
[ -f "$original" ] && [ -s "$original" ] || exit 1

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
# Keep the existing default, graphics, and recovery. The graphical menu places
# Unrooted beside the main target, ahead of More boot options.
if grep -Fq "pc.src=AndroidTV-Unrooted " "$original"; then exit 1; fi
unrooted_entry() {
    cat <<GRUB

menuentry "Android TV (Unrooted)" --class arc-fullscreen --hotkey=u --id lineage-$unrooted {
    search --no-floppy --set=root --file /AndroidTV-Unrooted/install-$unrooted.id
    linux /AndroidTV-Unrooted/kernel androidboot.hardware=pc androidboot.selinux=enforcing firmware_class.path=/vendor/firmware console=tty0 loglevel=4 printk.devkmsg=on pc.src=AndroidTV-Unrooted pc.id=$unrooted quiet
    initrd /AndroidTV-Unrooted/initrd.img
}
GRUB
}
if grep -q '^submenu "More boot options" --class arc-more ' "$original"; then
    added=0
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in 'submenu "More boot options" --class arc-more '*)
            if [ "$added" = 0 ]; then
                unrooted_entry
                added=1
            fi;;
        esac
        case "$line" in
            *'set theme="$prefix/theme/theme.txt"'*)
                printf '%s\n' "$line" | sed 's|/theme/theme\.txt|/theme/theme-dual.txt|';;
            *) printf '%s\n' "$line";;
        esac
    done < "$original"
else
    cat "$original"
    unrooted_entry
fi
