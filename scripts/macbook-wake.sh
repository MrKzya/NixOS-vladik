#!/usr/bin/env bash
# Run against /sys or a test fixture. Never walk upwards from an input device.
set -u
cd "${1:?sysfs root}" || exit 1
phase=${2:?phase}
[[ $phase == pre || $phase == post ]] || exit 1

disable_wake() {
    local file=$1/power/wakeup before after
    [[ -r $file ]] && read -r before < "$file" || return 0
    if [[ $before == enabled ]]; then
        printf 'disabled\n' > "$file" || printf 'Wake write failed for %s\n' "$1" >&2
    fi
    read -r after < "$file" || after=unknown
    printf 'T2 wake %s %s %s -> %s\n' "$phase" "$1" "$before" "$after"
}

for dev in bus/pci/devices/*; do
    [[ -r $dev/vendor && -r $dev/device && $(<"$dev/vendor") == 0x14e4 ]] || continue
    driver=$(readlink "$dev/driver") || continue
    case "$(<"$dev/device"):${driver##*/}" in
        0x4488:brcmfmac|0x5fa0:hci_bcm4377) disable_wake "$dev" ;;
    esac
done

# Only the dedicated HID function, never the composite Apple USB device.
for dev in bus/hid/drivers/t2_precision_trackpad/*:*; do
    [[ -L $dev ]] && disable_wake "$dev"
done

# Single-interface USB boot mice only. Leave hubs and receivers with keyboards alone.
for dev in bus/usb/devices/*:1.0; do
    usb=${dev%:1.0}
    [[ -r $dev/bInterfaceProtocol && -r $usb/bNumInterfaces ]] || continue
    [[ $(<"$usb/bNumInterfaces") =~ ^[[:space:]]*1$ &&
       $(<"$dev/bInterfaceClass") == 03 && $(<"$dev/bInterfaceSubClass") == 01 &&
       $(<"$dev/bInterfaceProtocol") == 02 ]] || continue
    disable_wake "$usb"
done
exit 0
