#!/usr/bin/env bash
# This script only runs inside the disposable QEMU guest.
set -euo pipefail
umask 077
[[ $EUID == 0 && $PWD == /run/v33 && -d /sys/firmware/efi && -f repo.bundle ]]
[[ $(systemd-detect-virt --vm) =~ ^(kvm|qemu)$ ]]
[[ $(cat /sys/block/vda/serial) == V33-DISPOSABLE ]]
[[ $(cat /sys/block/vdb/serial) == V33-SEED && $(cat /sys/block/vdb/ro) == 1 ]]
[[ $(blockdev --getsize64 /dev/vda) == 68719476736 ]]
[[ $(lsblk -dnro NAME,TYPE,RO | awk '$2=="disk" && $3==0 {print $1}') == vda ]]
[[ $(lsblk -nrpo NAME /dev/vda) == /dev/vda && -z $(wipefs -n -o TYPE --noheadings /dev/vda) ]]
for cmd in git nix jq script sfdisk mkfs.fat mkfs.btrfs; do command -v "$cmd" >/dev/null; done
git init -q repo
git -C repo fetch -q ../repo.bundle HEAD
git -C repo checkout -q --detach FETCH_HEAD
cd repo
nix_eval=(nix --extra-experimental-features 'nix-command flakes' eval --json --no-update-lock-file)
profile="path:$PWD#nixosConfigurations.vm"
settings=$("${nix_eval[@]}" "$profile" --apply "$(<installer/profile.nix)")
report=$("${nix_eval[@]}" "$profile" --apply "$(<installer/cache.nix)")
paths=$(jq -er '[.image,.modules] + .externalModules | unique[]' <<< "$report")
while IFS= read -r path; do
    nix-store --realise "$path" --indirect --add-root "/run/v33/${path##*/}" --option max-jobs 0 --option builders "" --option require-sigs true
done <<< "$paths"

sfdisk /dev/vda <<'LAYOUT'
label: gpt
size=1GiB, type=c12a7328-f81f-11d2-ba4b-00a0c93ec93b
type=0fc63daf-8483-4772-8e79-3d69d8477de4
LAYOUT
udevadm settle
mkfs.fat -F32 /dev/vda1
mkfs.btrfs /dev/vda2
udevadm settle
# shellcheck source=installer/storage.sh
source installer/storage.sh
storage_scan
root=$(storage_partition_ref /dev/vda2)
esp=$(storage_partition_ref /dev/vda1)
jq -n --argjson settings "$settings" --argjson root "$root" --argjson efi "$esp" '
    {version:1,profile:"vm",settings:($settings | .user="vmtester" | .timezone="UTC"),
     dns:{mode:"system",addresses:[]},firmware:"none",root:$root,efi:$efi}' > ../plan.json
run_installer() {
    script --echo never --quiet --return --command "bash install.sh --plan ../plan.json $1" /dev/null
}
printf '\n' | run_installer --dry-run
password=$(od -An -N12 -tx1 /dev/urandom | tr -d ' \n')
printf '\nINSTALL\n%s\n%s\nn\n' "$password" "$password" | run_installer ''
mount -t btrfs -o ro,rescue=nologreplay,subvolid=5 /dev/vda2 /mnt
trap 'umount /mnt' EXIT
mount -t vfat -o ro /dev/vda1 /mnt/boot
trap 'umount /mnt/boot; umount /mnt' EXIT
test -s /mnt/boot/EFI/BOOT/BOOTX64.EFI
test -s /mnt/boot/grub/grub.cfg
grep -i 'theme' /mnt/boot/grub/grub.cfg >/dev/null
test ! -e /mnt/.nixos-vladik-install
if fresh_root /mnt; then
    echo 'Finished installation still passes the empty-root check.' >&2
    exit 1
fi
awk -F: '$1=="vmtester" && $2 ~ /^\$/ {ok=1} END {exit !ok}' /mnt/etc/shadow
test "$(stat -c %a /mnt/var/log/nixos-vladik-install.log)" == 600
dest=/mnt/etc/nixos/NixOS-vladik
test "$(git -C "$dest" rev-parse HEAD)" == "$(git rev-parse HEAD)"
for file in installer.local.nix settings.local.json hardware.generated.local.nix; do
    test -s "$dest/hosts/vm/$file"
    git -C "$dest" check-ignore "hosts/vm/$file"
done
printf 'Verified target. Guest login: vmtester / %s\nPower off the guest to continue.\n' "$password"
