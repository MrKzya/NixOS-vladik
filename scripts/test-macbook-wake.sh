#!/usr/bin/env bash
set -euo pipefail
script=$1
root=$(mktemp -d)
trap 'rm -rf -- "$root"' EXIT
cd "$root"
pci=bus/pci/devices
hid=bus/hid/drivers/t2_precision_trackpad
usb=bus/usb/devices
for dev in "$pci"/{wifi,bt,bridge,wrong} keyboard trackpad lid rtc "$usb"/{mouse,combo,key}; do
    mkdir -p "$dev/power"
    echo enabled > "$dev/power/wakeup"
done
for dev in wifi bt bridge wrong; do
    echo 0x14e4 > "$pci/$dev/vendor"
    echo 0x4488 > "$pci/$dev/device"
done
echo 0x5fa0 > "$pci/bt/device"
ln -s /drivers/hci_bcm4377 "$pci/bt/driver"
ln -s /drivers/brcmfmac "$pci/wifi/driver"
ln -s /drivers/pcieport "$pci/bridge/driver"
echo 0x0000 > "$pci/wrong/device"
ln -s /drivers/brcmfmac "$pci/wrong/driver"
mkdir -p "$hid"
ln -s "$root/trackpad" "$hid/0003:1234"
for dev in mouse combo key; do
    mkdir -p "$usb/$dev:1.0"
    echo 1 > "$usb/$dev/bNumInterfaces"
    echo 03 > "$usb/$dev:1.0/bInterfaceClass"
    echo 01 > "$usb/$dev:1.0/bInterfaceSubClass"
    echo 02 > "$usb/$dev:1.0/bInterfaceProtocol"
done
echo 2 > "$usb/combo/bNumInterfaces"
echo 01 > "$usb/key:1.0/bInterfaceProtocol"
for phase in pre post pre; do
    echo enabled > "$pci/wifi/power/wakeup"
    bash "$script" "$root" "$phase"
    for dev in "$pci"/{wifi,bt} trackpad "$usb/mouse"; do
        [[ $(<"$dev/power/wakeup") == disabled ]]
    done
    for dev in "$pci"/{bridge,wrong} keyboard lid rtc "$usb"/{combo,key}; do
        [[ $(<"$dev/power/wakeup") == enabled ]]
    done
done
