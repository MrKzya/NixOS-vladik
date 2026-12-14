# Wi-Fi BCM4377b на MacBookAir9,1

## Что установлено

На физическом MacBookAir9,1 с ядром T2 6.18.35 и firmware из собственной macOS Sequoia подтверждены подключение к домашней WPA2-сети, подключение к точке доступа iPhone и HTTPS через `wlan0`. Использовался `iwd`, без `wifiHostHandshake`. Bluetooth-контроллер определяется и включается, но в журнале остаются тайм-ауты HCI. После неудачного suspend Wi-Fi на этом устройстве восстанавливался только перезагрузкой. [Сбой сна и последовательность проверки](MACBOOK-SUSPEND.md)

- Закреплённое ядро T2 6.18.35 содержит `brcmfmac`, `brcmfmac-wcc` и `hci_bcm4377`. Драйвер PCIe сопоставляет BCM4377 с `brcmfmac4377b3-pcie` и запрашивает firmware, NVRAM, CLM и txcap. Для Apple он сначала перебирает варианты по плате, модулю, производителю, версии OTP и антенне. Затем пробует общее имя. Отдельные неудачные попытки поиска допустимы, если потом выбран подходящий файл. [PCIe в Linux 6.18.35](https://github.com/gregkh/linux/blob/v6.18.35/drivers/net/wireless/broadcom/brcm80211/brcmfmac/pcie.c) · [Порядок поиска](https://github.com/gregkh/linux/blob/v6.18.35/drivers/net/wireless/broadcom/brcm80211/brcmfmac/firmware.c)
- Журнал физического MacBookAir9,1 до импорта firmware подтвердил, что Wi-Fi запрашивает `fiji`: от `brcmfmac4377b3-pcie.apple,fiji-SPPR-u-3.1-X3.bin` до `brcmfmac4377b3-pcie.apple,fiji.bin`. Все эти запросы завершились `-2` (файл отсутствует), затем драйвер сообщил `Dongle setup failed`. Bluetooth отдельно запрашивает `brcmbt4377b3-apple,formosa-u.bin` и `brcmbt4377b3-apple,formosa.bin`. Импорт сохраняет `fiji` для Wi-Fi firmware, NVRAM, CLM и txcap, включая версии OTP с точками, а `formosa` — для Bluetooth. [Сравнение с MacBook Air 2020 на CachyOS](https://iceunit.com/guide/wifi-firmware/)
- Omarchy определяет T2 по PCI ID, ставит `linux-t2` и `apple-bcm-firmware-fetcher`, который читает существующий том APFS в режиме только чтения, извлекает firmware и перезагружает драйвер. Отдельный скрипт задаёт маску `0x82000` для выключения firmware offload в режимах клиента и точки доступа. Остальные параметры Omarchy относятся к его ядру, питанию и устройствам. Этот проект сохраняет свой текущий профиль и использует более узкую маску `0x2000` только по запросу, для теста клиентского WPA через `wpa_supplicant`. [Установка Omarchy](https://github.com/omacom/omarchy/blob/02e76235e87652723ee6de22df2f17e2787d2ae7/install/hardware/apple/fix-t2.sh) · [Исходник извлечения Omarchy](https://github.com/omacom/omarchy-pkgs/blob/master/pkgbuilds/apple-bcm-firmware-fetcher/apple-bcm-firmware-fetcher.sh) · [Обход WPA в Omarchy](https://github.com/omacom/omarchy/blob/02e76235e87652723ee6de22df2f17e2787d2ae7/install/hardware/apple/fix-brcmfmac-supplicant.sh) · [Флаги драйвера](https://github.com/gregkh/linux/blob/v6.18.35/drivers/net/wireless/broadcom/brcm80211/brcmfmac/feature.h)
- T2 Linux документирует экспорт из macOS и извлечение из Apple Recovery. Arch ISO поставляет извлечение из установленной macOS, NixOS T2 ISO — утилиту извлечения, а закреплённый nixos-hardware может декларативно скачать Recovery и извлечь firmware с проверкой хеша. Для этого MacBook предпочтителен архив собственной Sequoia. Достаточно импортировать его один раз. `hardware.firmware` подключает ту же локальную копию в каждом поколении. [Экспорт t2linux](https://wiki.t2linux.org/guides/wifi-bluetooth/) · [Конвертер Broadcom](https://github.com/t2linux/wiki/blob/master/docs/tools/firmware.sh) · [Arch ISO](https://github.com/t2linux/archiso-t2) · [NixOS T2 ISO](https://github.com/t2linux/nixos-t2-iso) · [Извлечение из Recovery](https://github.com/NixOS/nixos-hardware/tree/ff49dbf39553717ac8e0f4d5085fa0ca10c1031f/apple/t2/pkgs/brcm-firmware) · [Патчи T2](https://github.com/t2linux/linux-t2-patches/tree/facf1c778667c3ef62104949ef64c75ce7e43b0a)
- Если загрузка firmware успешна, различайте сбой WPA, зависание командного кольца и отказ перехода PCI в D3. Последние два воспроизводились на этой модели и с сетевыми параметрами Omarchy. Отключение рандомизации MAC не устраняло зависание кольца. Принудительный перепривяз драйвера вне состояния D0 приводил к зависанию системы. Автоматический перепривяз при пробуждении здесь не используется. [Отчёт о командном кольце](https://github.com/t2linux/kernel/issues/32) · [Отчёт Wi-Fi, Bluetooth и D3](https://github.com/omacom/omarchy/issues/11264)

`iwd` остаётся исходным бэкендом. В закреплённом наборе пакетов доступен `wpa_supplicant` 2.12. Отчёт о регрессии 2.11 объясняет происхождение обхода, но для работы 2.12 на этом MacBook нужны аппаратные результаты. Режим `mySystem.macbook.wifiHostHandshake = true;` предназначен для отдельного теста, когда сеть уже видна, а на рабочей WPA2-сети не заканчивается ассоциация. Уберите явный `wifiBackend = "iwd"`, если он задан локально. На 6.18.35 отключение firmware supplicant также убирает объявляемый драйвером SAE offload. WPA3 при этом может не поддерживаться, если firmware не предоставляет отдельный `SAE_EXT` для userspace. Поэтому не включайте этот режим в первый тест и проверяйте WPA3 отдельно с параметрами по умолчанию. [Регрессия wpa_supplicant](https://lists.infradead.org/pipermail/hostap/2024-August/042893.html) · [Объявление возможностей в ядре](https://github.com/gregkh/linux/blob/v6.18.35/drivers/net/wireless/broadcom/brcm80211/brcmfmac/cfg80211.c)

Для диагностики конфликтов проверьте, что Wi-Fi PCI-функция привязана к `brcmfmac` и не загружены `wl` или `b43` для неё. `hci_bcm4377` обслуживает отдельную PCI-функцию Bluetooth и требует собственных файлов. Само наличие модуля или контроллера не подтверждает работоспособность Bluetooth. [Драйверы и извлечение Bluetooth](https://wiki.t2linux.org/guides/wifi-bluetooth/)

## Сборка и проверка

1. Если `firmware.tar` и `hosts/macbook/firmware/brcm` отсутствуют, загрузитесь в macOS, создайте архив опцией **Create a tarball** скрипта t2linux и перенесите его в NixOS. Выполните импорт и включите локальную firmware по [инструкции MacBook T2](MACBOOK-T2.md#импорт-sequoia-в-установленную-nixos). Если каталог уже есть, сначала сохраните его и локальный модуль для отката. Храните архив и файлы firmware вне Git.
2. Из корня рабочей копии на MacBook проверьте, что для этой конфигурации уже есть оба объекта ядра. При ошибке остановитесь и проверьте, что профиль указывает на то же ядро, что и рабочее поколение.

```bash
bash <<'BASH'
set -euo pipefail
flake="path:$PWD#macbook"
report=$(nix eval --json --no-update-lock-file "path:$PWD#nixosConfigurations.macbook" \
  --apply "$(cat installer/cache.nix)")
jq -er '[.image, .modules] | unique[]' <<< "$report" | while IFS= read -r path; do
  nix-store --check-validity "$path"
done
sudo nixos-rebuild dry-build --no-update-lock-file --flake "$flake"
BASH
```

3. Если план не собирает ядро T2, выполните `sudo nixos-rebuild boot --no-update-lock-file --flake "path:$PWD#macbook"` и перезагрузитесь. Первый тест проведите с USB Ethernet подключённым. Команды ниже выводят этапы диагностики, запрашивают пароль интерактивно и применяют выбранное подключение только к интерфейсу Wi-Fi.

```bash
bash <<'BASH'
set -u
uname -r
cat /sys/class/dmi/id/product_name
for dev in /sys/bus/pci/devices/*; do
  [[ $(<"$dev/vendor") == 0x14e4 ]] || continue
  printf '%s %s %s\n' "${dev##*/}" "$(<"$dev/device")" "$(readlink "$dev/driver")"
done
lsmod | grep -E '^(brcmfmac|brcmfmac_wcc|hci_bcm4377|wl|b43)\b' || :
modprobe -c | grep -E '^options brcmfmac ' || :
rfkill list
nmcli -f DEVICE,TYPE,STATE device
sudo journalctl -b -k | grep -Ei 'brcmfmac|hci_bcm4377|D3' || :
nmcli radio wifi on
wifi=$(nmcli -t -f DEVICE,TYPE device | awk -F: '$2 == "wifi" {print $1; exit}')
if [[ -z $wifi ]]; then
  printf 'No Wi-Fi interface found. Check the kernel log and firmware first.\n'
  exit 1
fi
nmcli -f SSID,CHAN,SIGNAL,SECURITY device wifi list ifname "$wifi" --rescan yes
IFS= read -rp 'SSID to test: ' ssid </dev/tty
nmcli --ask device wifi connect "$ssid" ifname "$wifi" </dev/tty
ip -brief address show "$wifi"
sudo curl --interface "$wifi" --noproxy '*' --fail --max-time 15 \
  https://cache.nixos.org/nix-cache-info
bluetoothctl list
sudo journalctl -b -k | grep -Ei 'brcmfmac|hci_bcm4377|D3' || :
BASH
```

Сначала проверьте WPA2, затем отдельно WPA3 и возврат после сна. Если подтвердится сбой WPA только после успешного сканирования, повторите тест WPA2 в поколении с `wifiHostHandshake = true;`. Если журнал показывает тайм-ауты `brcmf_msgbuf_query_dcmd` или `commonring`, сохраните лог и перезагрузитесь в рабочее поколение. При публикации диагностического вывода скройте личные SSID, MAC и IP.

## Откат

В GRUB выберите предыдущее рабочее поколение. Для возврата к исходному поведению уберите `wifiHostHandshake` и при необходимости восстановите прежний каталог firmware или прежние параметры её подключения в локальном модуле. Следующую сборку снова проверьте на том же закреплённом ядре.
