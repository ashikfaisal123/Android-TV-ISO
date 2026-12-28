# pc-installd sorts its entries independently of the selected installation.
# Keep only a generated top-level entry eligible for the TV hotkey.
/^set default=lineage-[[:alnum:]]+$/ {
    wanted = substr($0, length("set default=") + 1)
}
/^(menuentry|submenu) "/ { entries = 1 }
entries { recovery[++lines] = $0 }
/^menuentry "/ && wanted && $(NF-1) == wanted && $NF == "{" {
    copying = 1
    found++
}
copying {
    line = $0
    if (!primary) sub(/ *\{$/, " --class arc-tv --hotkey=t {", line)
    # This one dedicated TV entry uses the upstream-supported PcRoot provider.
    # Leave the saved original and every recovery entry byte-for-byte unchanged.
    if (line ~ /^[[:space:]]+linux[[:space:]]/) {
        if (line ~ /(^|[[:space:]])pc[.]ksu=[^[:space:]]+/)
            sub(/pc[.]ksu=[^[:space:]]+/, "pc.ksu=0", line)
        else line = line " pc.ksu=0"
    }
    primary = primary line "\n"
    if ($0 == "}") copying = 0
}
END {
    if (found != 1 || copying) exit 1
    printf "%s", primary
    print "submenu \"More boot options\" --class arc-more --hotkey=m --id arc-more {"
    print "    set timeout=-1"
    print "    set default=0"
    print "    if [ -n \"$theme\" ]; then"
    print "        set theme=\"$prefix/arc-tv/theme/recovery-theme.txt\""
    print "        export theme"
    print "    fi"
    print "    menuentry \"Original text boot menu\" {"
    print "        unset theme"
    print "        configfile $prefix/grub.cfg.before-arc-theme"
    print "    }"
    for (i = 1; i <= lines; i++) print "    " recovery[i]
    print "}"
}
