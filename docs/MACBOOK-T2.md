# MacBook Air 2020 с Apple T2

Целевая модель `MacBookAir9,1` использует Core i3-1000NG4, 8 ГиБ RAM, Intel Iris Plus и экран 2560 × 1600. Владелец установил V3.1 с NixOS 26.11, Niri 26.04 и подписанным ядром 6.18.35 с `apple-bce`. На этом ядре он проверил ручной suspend, сон при закрытии крышки и пробуждение при её открытии. После открытия крышки наблюдалась небольшая задержка. [Ядро и кеш](BINARY-CACHE.md)

## Подготовка и dual boot

Модель в macOS определяется командой `sysctl -n hw.model`, разметка — `diskutil list internal physical`. Перед выделением места через Disk Utility требуется проверенная резервная копия Time Machine. Apple ESP, APFS и Recovery сохраняются. Используется `t2-iso-minimal`. В macOS Recovery штатные настройки для загрузки Linux — **No Security** и **Allow booting from external or removable media**. Они отключают проверку подписи загрузки Intel CPU и разрешают запуск со съёмного носителя. Live запускается через Option. При неработающем Wi‑Fi подходит USB-Ethernet. [Time Machine](https://support.apple.com/en-us/104984) · [Startup Security Utility](https://support.apple.com/en-us/102522) · [Подготовка T2](https://wiki.t2linux.org/guides/preinstall/)

Установщик проверяет два ESP и APFS на том же GPT-диске, что и корень NixOS. Запись идёт в отдельный Linux ESP после проверки реальных PARTUUID, типа GPT и монтирования `/boot`. GRUB устанавливает `EFI/BOOT/BOOTX64.EFI` без записи NVRAM и OS Prober. В проверке внутри `nixos-enter` типы читаются напрямую через `lsblk --properties-by blkid`. После установки проверяются Linux через **EFI Boot** в Option, macOS через Option и обычная загрузка macOS. [Установка](INSTALLATION.md)

## Broadcom BCM4377

Установщик оставляет firmware выключенной по умолчанию. Для этого Air первый вариант аппаратного теста — `archive` из установленной macOS Sequoia. В поддерживаемом скрипте t2linux для macOS используется режим **Create a tarball**. Полученный `firmware.tar` хранится на внешнем носителе и указывается в меню установщика. Этот способ получает файлы с собственной системы без записи на Apple ESP или APFS из Linux. Для импорта проверяются `brcmfmac4377b3-pcie.apple,fiji*` с Wi‑Fi `.bin` и NVRAM `.txt`, подходящие CLM/txcap и отдельные Bluetooth `brcmbt4377b3-apple,formosa*`. Об отсутствии CLM или Bluetooth-файла выводится сообщение. [Извлечение t2linux](https://wiki.t2linux.org/guides/wifi-bluetooth/) · [Исходник PCIe-драйвера 6.18.35](https://github.com/gregkh/linux/blob/v6.18.35/drivers/net/wireless/broadcom/brcm80211/brcmfmac/pcie.c)

Допустимы `live` для готовых файлов из `/lib/firmware/brcm` и варианты Apple Recovery `sonoma`, `ventura`, `monterey`. Recovery использует закреплённый рецепт nixos-hardware. Sonoma ранее поднимала интерфейс V2, но соединение завершалось ошибками сканирования и WPA. Ventura и Monterey остаются отдельными сравнительными тестами. Импортированные файлы лежат в игнорируемом `hosts/macbook/firmware/brcm`. [Firmware nixos-hardware](https://github.com/NixOS/nixos-hardware/tree/ff49dbf39553717ac8e0f4d5085fa0ca10c1031f/apple/t2/pkgs/brcm-firmware)

`mySystem.macbook.wifiBackend = "wpa_supplicant";` позволяет сравнить ассоциацию с исходным `iwd`. Ошибка командного кольца `brcmfmac` наблюдалась и с WPA Supplicant. Наличие SSID само по себе не подтверждает успешную передачу данных. Bluetooth проверяется отдельно по контроллеру, сканированию, сопряжению и аудио. [Отчёт BCM4377 о сбое командного кольца](https://github.com/t2linux/kernel/issues/32)

```bash
lspci -nnk | grep -A3 -Ei 'network|bluetooth'
sudo journalctl -b -k | grep -Ei 'brcmfmac|hci_bcm4377|firmware'
nmcli device wifi list
nmcli --ask device wifi connect "$SSID"
curl --fail --max-time 10 https://cache.nixos.org/nix-cache-info
bluetoothctl show
```

### Импорт Sequoia в установленную NixOS

Для BCM4377b на MacBookAir9,1 проверьте также [разбор Wi-Fi, WPA и восстановления после сна](MACBOOK-WIFI.md). Старый фильтр искал Wi-Fi под именем Bluetooth и мог пропускать версии OTP с точкой. Если локальной копии нет, начните с экспорта из macOS. Если она уже была, сохраните её для отката и повторите импорт из исходного архива.

1. В Sequoia скачайте скрипт firmware из инструкции t2linux для macOS. Запустите `bash "$HOME/Downloads/firmware.sh"` в Terminal, если сохранили скрипт под этим именем. Выберите **Create a tarball** и перенесите полученный `firmware.tar` с помощью внешнего носителя в `~/Downloads/` на NixOS. Этот режим не записывает файлы на Apple ESP. [Скачать firmware.sh](https://wiki.t2linux.org/tools/firmware.sh) · [Инструкция t2linux](https://wiki.t2linux.org/guides/wifi-bluetooth/#on-macos)
2. В установленной NixOS выполните блок из корня рабочего checkout. Он использует фильтр установщика для MacBookAir9,1 и останавливается при наличии ранее импортированной копии.

```bash
bash -s -- "$HOME/Downloads/firmware.tar" <<'BASH'
set -euo pipefail
umask 077
model=$(cat /sys/class/dmi/id/product_name)
[[ $model == MacBookAir9,1 ]]
test -f "$1"
source ./installer/configuration.sh
fail() { printf '%s\n' "$*" >&2; return 1; }
destination=hosts/macbook/firmware/brcm
git check-ignore "$destination" hosts/macbook/hardware-configuration.local.nix
if [[ -e $destination || -L $destination ]]; then
  printf '%s\n' 'Firmware directory already exists.' >&2
  exit 1
fi
mkdir -p -- "${destination%/*}"
staging=$(mktemp -d "${destination%/*}/.brcm.XXXXXXXX")
trap 'rm -rf -- "$staging"' EXIT
firmware_import "$1" "$staging"
mv -T --no-clobber -- "$staging" "$destination"
test ! -e "$staging"
BASH
```

3. Создайте `hosts/macbook/hardware-configuration.local.nix` со следующим содержимым. Если модуль уже есть, перенесите в него две настройки, сохранив остальные параметры и добавив `lib` к аргументам при необходимости.

```nix
{ lib, ... }: {
  mySystem.macbook.localFirmware.enable = lib.mkForce true;
  hardware.apple-t2.firmware.enable = lib.mkForce false;
}
```

4. Соберите профиль и перезагрузитесь в новое поколение, чтобы драйвер запросил firmware заново.

```bash
sudo nixos-rebuild build --no-update-lock-file --flake "path:$PWD#macbook"
sudo nixos-rebuild boot --no-update-lock-file --flake "path:$PWD#macbook"
sudo reboot
```

Архив, firmware и локальный модуль храните вне Git. Nix Store хранит копию firmware для драйвера, поэтому такое поколение и его зависимости следует оставить вне публичного бинарного кеша.

### Диагностика после импорта

```bash
sudo journalctl -b -k | grep -Ei 'brcmfmac|hci_bcm4377|firmware|D3'
nmcli -f DEVICE,TYPE,STATE device
nmcli radio wifi on
nmcli device wifi list --rescan yes
nmcli --ask device wifi connect 'ИМЯ_СЕТИ'
curl --noproxy '*' --fail --max-time 10 https://cache.nixos.org/nix-cache-info
bluetoothctl list
bluetoothctl show
```

`nmcli --ask` запрашивает пароль без записи в историю оболочки. Сверьте запрошенные в журнале имена файлов с содержимым `hosts/macbook/firmware/brcm`. Проверьте ответ HTTPS и повторное подключение после сна. Для Bluetooth проверьте сканирование, сопряжение и звук.

При загруженной firmware и сбое ассоциации сравните бэкенды NetworkManager на одной сети. Добавьте `mySystem.macbook.wifiBackend = "wpa_supplicant";` в локальный модуль, пересоберите профиль и повторите проверки. Уберите эту строку для возврата к `iwd`. Если в журнале есть ошибка загрузки файла или тайм-аут командного кольца, сначала диагностируйте драйвер.

## Сон и пробуждение

На физическом MacBookAir9,1 с работающим Wi-Fi и firmware Sequoia ядро 6.18.35 прерывает `deep` и `s2idle` с тайм-аутом D3 у `brcmfmac`. Завершение работы юнита со статусом ошибки после выхода из suspend в этом случае означает, что сон был прерван. [Разбор журнала и план аппаратных проверок](MACBOOK-SUSPEND.md)

В V2 тайм-аут D3 у BCM4377 прерывал suspend. Без проблемной firmware `deep` восстанавливался после открытия крышки с задержкой ввода, а `s2idle` быстро просыпался от кнопки и не просыпался от крышки. Расход батареи не измерен. Случай повторного появления Enter наблюдался и без Broadcom. Для нового `t2bce` отдельно задокументирован сбой восстановления VHCI при быстрых циклах S3. Эти данные не устанавливают причину Enter и не описывают поведение `apple-bce` в V3. [Отчёт о D3 и Bluetooth](https://github.com/omacom/omarchy/issues/11264) · [Регрессия VHCI](https://github.com/t2linux/kernel/issues/24)

Сопровождающий Broadcom принял общий патч, который допускает продолжение suspend после тайм-аута D3 ACK при выключенном Wake-on-WLAN. Специальный патч для BCM4377 заменён общим. В исходнике 6.18.35 и списке закреплённых T2-патчей этого исправления нет. Оно не лечит сбой командного кольца при активном Wi‑Fi. V3 не выгружает драйверы при suspend и не меняет ACPI wakeup. Для обратимого сравнения без Wi‑Fi существует `mySystem.macbook.blacklistBroadcomWifi = true;`. [Решение сопровождающего Broadcom](https://lore-kernel.gnuweeb.org/linux-wireless/20261004122824.1390579-1-arend.vanspriel%40broadcom.com/T/)

V3.2 включает подтверждённый suspend и действие крышки на батарее и от зарядки. Уберите временные переопределения `sleep.conf` и `logind.conf`, если они остались от ручного теста. DMS управляет DPMS через Niri, блокировкой и таймерами, а logind обрабатывает закрытие крышки. Для диагностики аппаратного сбоя установите `mySystem.laptopPower.suspend.enable = false;` в локальном модуле и пересоберите систему. Это выключит suspend и действие крышки, сохранив таймеры дисплея и блокировки. [Значения таймеров](CONFIGURATION.md#питание-ноутбука)

```bash
cat /sys/power/mem_sleep
cat /proc/acpi/wakeup
systemctl suspend
sudo journalctl -b -k | grep -Ei 'apple.bce|t2bce|vhci|brcmfmac|PM:|HID'
```

Для обоих доступных режимов записываются время появления картинки, время возврата ввода, способ пробуждения и расход батареи за сопоставимый интервал. Проверяются повторные циклы и Enter в пустом терминале. Доступные режимы можно переключать для отдельного теста через `systemd.sleep.settings.Sleep.MemorySleepMode` в локальном модуле.

## Клавиатура и дисплей

`mySystem.macbook.macOSKeybindings.enable` включает сочетания Command в Niri. xremap применяет сочетания вкладок и навигации к известным ID приложений. В графических приложениях работают Ctrl и переназначенные сочетания Cmd для редактирования. В Kitty `Ctrl+C/D/Z/L/R` передаются терминалу, `Ctrl+Shift+C/V` копируют и вставляют, а Cmd+T/W управляют вкладками Kitty.

| Клавиши | Действие |
| --- | --- |
| Cmd+Space, Cmd+Enter, Cmd+Q | Vicinae, Kitty, закрытие окна |
| Cmd+Tab, Cmd+Shift+Tab | Недавние окна Niri |
| Cmd+T/W/Shift+T, Cmd+L/R/Shift+R, Cmd+N | Вкладки, адрес, обновление и новое окно в браузере. В VS Code и Obsidian используются применимые сочетания |
| Cmd+Alt+C/L/T/W/Tab | Центрирование, блокировка, плавающее окно, вкладки Niri, предыдущее рабочее пространство |
| Cmd+O | Обзор Niri |
| F1/F2, F5/F6 | Яркость дисплея и подсветка клавиатуры по разным шкалам. Удержание повторяет шаги |
| F7–F12 | Управление проигрывателем и звуком |

На `eDP-1` установлен масштаб **1.6**. Разрешение и частота берутся из предпочтительного режима EDID. Для экрана входа Ly загружает Terminus 16×32 в свою TTY. Яркость регулируется в аппаратных единицах `intel_backlight` и `:white:kbd_backlight`. F2 возвращает дисплей с 0 на 1%. Движение мыши восстанавливает автоматически погашенную подсветку клавиатуры, ручной ноль сохраняется. `mySystem.macbook.keyboardBacklight.idle.enable` отключает 60-секундный таймер подсветки клавиатуры отдельно от DPMS. `mySystem.macbook.zram.enable` добавляет ZRAM с логическим пределом 50% RAM и по умолчанию выключен.

Владелец подтвердил `KEY_FN` (464, `MSC_SCAN ff0003`). Udev создаёт `/dev/input/macbook-internal-keyboard` для интерфейса с клавишами Fn, A и Space. `eventN` может поменяться после пробуждения. Короткое одиночное нажатие Fn выдаёт `F24`, удержание и сочетания сохраняют исходный Fn. Alt+Shift остаётся запасным переключателем. `macOSKeybindings.fnKey = null` отключает переназначение Fn. Для диагностики используйте журнал и, при необходимости, `evtest` после остановки xremap. [Niri IPC в xremap](https://github.com/xremap/xremap/blob/v0.15.18/doc/running_with_sudo.md)

```bash
readlink -e /dev/input/macbook-internal-keyboard
journalctl --user -b -u macbook-shortcuts.service
systemctl --user stop macbook-shortcuts.service
sudo nix shell nixpkgs#evtest -c evtest
systemctl --user reset-failed macbook-shortcuts.service
systemctl --user start macbook-shortcuts.service
niri msg --json windows
niri msg outputs
```

В Niri 26.04 длина горизонтального свайпа зашита в алгоритме движения и выбора точки остановки. `mySystem.macbook.adjacentSwipe.enable = true;` включает экспериментальный патч этой же версии. Короткий горизонтальный свайп тремя пальцами выбирает соседнюю колонку, длинный позволяет пройти несколько. [Сочетания и проверка жестов](NIRI.md) Включение требует сборки Niri. Двухпальцевая прокрутка, вертикальные жесты и переключение в обзоре остаются в штатном режиме. [Жесты Niri](https://github.com/niri-wm/niri/wiki/Configuration%3A-Gestures)

На физическом MacBook Air 2020 владелец проверил V3.2, в том числе Fn, Command и Ctrl, шкалы яркости, ручной ноль, таймер 60 секунд, Ly, масштаб 1.6, сон по крышке и экспериментальный adjacentSwipe. Работа BCM4377 с firmware Sequoia подтверждена до сна. На KaiT2en 7.3.8 подтверждено восстановление Wi-Fi после S3. [Проверка подсветки и постоянного правила wake](MACBOOK-AUDIT.md) остаётся открытой.

### Проверка после suspend

Установите подсветку клавиатуры вручную на 0%, выполните `systemctl suspend` и разбудите MacBook. Сразу проверьте журнал и яркость LED. Для максимума 14660 ожидается 147. Повторите сон по крышке на зарядке и от батареи. Отдельно проверьте ручной ноль и выключение дисплея через DPMS при обычной работе. После 60 секунд бездействия подсветка клавиатуры должна снова гаснуть.

```bash
sudo journalctl -b -u systemd-suspend.service --no-pager
cat /sys/class/leds/:white:kbd_backlight/{brightness,max_brightness}
sudo journalctl -b -k | grep -Ei 'brcmfmac|hci_bcm4377|D3|suspend'
```

Сравните сон до и после импорта firmware. Если после импорта появились ошибки D3 и сбои сна, проверьте цикл с `mySystem.macbook.blacklistBroadcomWifi = true;` в локальном модуле и перезагрузкой. Уберите параметр, чтобы вернуть Wi-Fi. Если новая система не загружается, выберите рабочее поколение в GRUB.
