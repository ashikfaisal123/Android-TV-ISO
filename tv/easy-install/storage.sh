# Called only by the RAM-backed, interactive UEFI installer.
disk_tool() {
    tool=$1
    shift
    root=/system/etc/tv-apks/storage
    MKE2FS_CONFIG="$root/mke2fs.conf" "$root/ld-linux-x86-64.so.2" --library-path "$root" "$root/$tool" "$@"
}

# Refuse removable, USB, live-source, mounted, swap-backed or stacked devices.
# diskseq changes when the kernel assigns a disk name to a different device.
disk_identity() (
    disk=$1
    echo "$disk" | grep -Eq '^(sd[a-z]+|nvme[0-9]+n[0-9]+)$' || exit 1
    sys=/sys/class/block/$disk
    source_path=$(readlink -f "/sys/class/block/$source") || exit 1
    [ -r "$source_path/dev" ] || exit 1
    case "$source_path" in */virtual/*) exit 1;; esac
    path=$(readlink -f "$sys") || exit 1
    case "$path" in */usb[0-9]*/*|*/virtual/*) exit 1;; esac
    case "$source_path" in "$path"|"$path"/*) exit 1;; esac
    [ ! -e "$sys/partition" ] && [ "$(cat "$sys/removable")" = 0 ] &&
        [ "$(cat "$sys/ro")" = 0 ] && [ -b "/dev/block/$disk" ] || exit 1
    sectors=$(cat "$sys/size") && [ "$sectors" -ge 25165824 ] || exit 1
    for dev in "$sys" "$sys"/*/partition; do
        if [ "$dev" != "$sys" ]; then
            [ -e "$dev" ] || continue
            dev=${dev%/partition}
        fi
        id=$(cat "$dev/dev") || exit 1
        [ -z "$(ls -A "$dev/holders")" ] || exit 1
        if awk -v id="$id" '$3==id {found=1} END {exit !found}' /proc/1/mountinfo /proc/self/mountinfo; then exit 1; fi
        for swap in $(awk 'NR>1 {print $1}' /proc/swaps); do
            [ "$(readlink -f "$swap")" != "/dev/block/${dev##*/}" ] || exit 1
        done
    done
    seq=$(cat "$sys/diskseq") && [ -n "$seq" ] || exit 1
    printf '%s:%s:%s\n' "$path" "$seq" "$sectors"
)

prepare_disk() (
    disk=$1
    expected=$2
    [ -n "$expected" ] && [ "$(disk_identity "$disk")" = "$expected" ] || exit 1
    node=/dev/block/$disk
    disk_tool sgdisk --zap-all "$node" &&
        disk_tool sgdisk --clear --new=1:0:+512M --typecode=1:ef00 --change-name=1:AndroidEFI \
        --new=2:0:0 --typecode=2:8300 --change-name=2:AndroidTV "$node" || exit 1
    prefix=$disk
    case "$disk" in nvme*) prefix=${disk}p;; esac
    for n in 1 2; do
        for _ in $(seq 1 15); do
            [ -b "/dev/block/$prefix$n" ] && [ -e "/sys/class/block/$disk/$prefix$n/partition" ] && break
            sleep 1
        done
        [ "$(cat "/sys/class/block/$disk/$prefix$n/partition")" = "$n" ] || exit 1
    done
    # Verify kernel partition geometry before opening either filesystem for formatting.
    for n in 1 2; do
        partinfo=$(disk_tool sgdisk -i "$n" "$node") || exit 1
        first=$(printf '%s\n' "$partinfo" | awk '/First sector:/{print $3}')
        last=$(printf '%s\n' "$partinfo" | awk '/Last sector:/{print $3}')
        factor=$(($(cat "/sys/class/block/$disk/queue/logical_block_size") / 512))
        [ "$((first * factor))" = "$(cat "/sys/class/block/$disk/$prefix$n/start")" ] &&
            [ "$(((last - first + 1) * factor))" = "$(cat "/sys/class/block/$disk/$prefix$n/size")" ] || exit 1
    done
    disk_tool mkfs.fat -F 32 -n ANDROID_EFI "/dev/block/${prefix}1" &&
        disk_tool mke2fs -q -F -t ext4 -L AndroidTV "/dev/block/${prefix}2" && sync
)
