#!/usr/bin/env bash
# Run on an x86_64 Linux host. Only the guest can prepare the disposable filesystem.
set -euo pipefail

[[ $(uname -sm) == 'Linux x86_64' && $EUID != 0 ]] || {
    echo 'Use an unprivileged x86_64 Linux account.' >&2
    exit 1
}
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.."
iso=$(realpath -- "${1:?Pass the path to a NixOS Minimal ISO}")
bios=$(realpath -- "${2:?Pass the path to a combined OVMF.fd}")
[[ -f $iso && -f $bios && $iso != *,* && $bios != *,* && -w /dev/kvm ]]
[[ -z $(git status --porcelain --untracked-files=all) ]] || {
    echo 'The installer requires a clean committed checkout.' >&2
    exit 1
}
if git ls-files | grep -E '(^|/)firmware/|\.local\.(json|nix)$'; then
    echo 'Private inputs found in the Git tree.' >&2
    exit 1
fi

scratch=$(mktemp -d /var/tmp/vladik-qemu.XXXXXXXX)
git bundle create "$scratch/repo.bundle" HEAD
cp installer/tests/qemu-guest.sh "$scratch/guest.sh"
tar -C "$scratch" -cf "$scratch/seed.tar" guest.sh repo.bundle
qemu-img create -f qcow2 "$scratch/system.qcow2" 64G
vm=(qemu-system-x86_64 -machine "q35,accel=kvm" -cpu host -m 8192 -smp 4
    -bios "$bios" -nic "user,model=virtio-net-pci" -display "gtk,gl=on" -vga none -device virtio-vga-gl
    -drive "if=none,id=target,file=$scratch/system.qcow2,format=qcow2"
    -device "virtio-blk-pci,drive=target,serial=V33-DISPOSABLE")

printf 'Temporary directory: %s\n' "$scratch"
printf '%s\n' 'In the Minimal ISO terminal run:' \
    'sudo bash -c "mkdir /run/v33 && cd /run/v33 && tar xf /dev/vdb && bash guest.sh"'
"${vm[@]}" -boot once=d -cdrom "$iso" \
    -drive "if=none,id=seed,format=raw,readonly=on,file=$scratch/seed.tar" \
    -device "virtio-blk-pci,drive=seed,serial=V33-SEED"

read -rp 'After a successful install and guest shutdown, type BOOT to test the disk: ' answer
[[ $answer == BOOT ]] || exit 1
"${vm[@]}"
