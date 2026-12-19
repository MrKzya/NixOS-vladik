# MacBookAir9,1 (A2179) · проверка перед V3.3

## Чек-лист после сборки V3.3

- [ ] [Сборка и отдельный пункт GRUB](MACBOOK-SUSPEND.md#сборка-и-загрузка). Проверить старый резерв, новый пункт, 7.3.8, модули из updates и [deep]. Не запускать сон на старом ядре для этого сравнения.
- [ ] Два холодных старта без дока. Сфотографировать Ly до первого ввода и после смены TTY. Сравнить сетку и framebuffer по разделу ниже.
- [ ] Проверить ввод, Fn, Command, подсветку, [свайпы и выделение](NIRI.md#приёмка). Отдельно дождаться штатного погасания дисплея. Ввод должен сразу вернуть картинку без роста suspend_stats/success. Проверить блокировку.
- [ ] Сохранить работу. На столе, с открытой крышкой, начать с короткого `sudo systemctl suspend`. Проверить пробуждение встроенной клавишей. Если не вышло, коротко нажать питание. Проверить резерв отдельно, прежде чем продолжать. Не полагаться на один источник.
- [ ] В разных циклах проверить касание трекпада, внешнюю мышь, BT-контроллер и сетевую активность, каждый раз завершать тест клавишей. Записывать время и [журнал](MACBOOK-SUSPEND.md#проверка-причин-пробуждения). Норма за цикл — success +1, fail без изменений, один вход deep и возврат S3.
- [ ] Отдельно закрыть крышку сначала на 2, затем на 15 минут под наблюдением. Проверить, что пробуждение совпало с открытием. Сравнить с ручным сном. Повторить на AC и батарее. При раннем пробуждении сохранить IRQ, RTC и журнал сразу.
- [ ] После каждого цикла проверить клавиатуру, трекпад, яркость, звук, 8BitDo, Wi-Fi и HTTPS сразу и через минуту. Только после стабильных циклов выполнить [длинный тест и сравнение ядер](MACBOOK-POWER.md). Для этого поколения достаточно контрольного цикла, расширенную серию повторить при регрессии.

## Границы эксперимента

Владелец проверил загрузку обоих поколений. На 6.18.35 ввод и Wi-Fi до сна работали, D3 ACK timeout с BCM4377b срывал deep и s2idle, восстановить сеть удавалось перезагрузкой. На 7.3.8 после получения девяти готовых выходов сборка поколения заняла у владельца около 41 с. Патченные драйверы загружены из `updates/kait2en-wireless`, S3, датчик крышки и Wi-Fi после пробуждения подтверждены. Счётчики 4/0 относятся к ручному выключению PCI wake. После установки c2ca440 владелец подтвердил стабильный глубокий сон на физическом MacBook. Обработчики wake и набор модулей сохранены.

| Участок | Проверено по исходникам, Nix и готовым файлам | Что ещё установить |
|---|---|---|
| Стабильный профиль | `hardware.apple-t2`, apple-bce из 6.18.35, исходный путь ядра сохранён | Фактическое наличие рабочего пункта GRUB на конкретной машине |
| Эксперимент | `macbook.extendModules` и [ревизия e70bafc](https://github.com/LukeChannings/KaiT2en-NixOS/tree/e70bafc820d7e8e2281a8f2153b59298a2f53740). У моста 106b:1801 отдельные транспорт DMA и виртуальный USB-контроллер, звук обслуживает snd-apple-t2 для 106b:1803. Старые apple-bce/t2bce удалены из списков и занесены в blacklist | Какие драйверы реально связаны с устройствами после холодной загрузки и S3 |
| initrd | apple-t2-bridge, apple-t2-vhci-hcd, t2hid, t2smc и t2sbs. Зависимости и softdep требуют t2hid до VHCI, t2smc до t2sbs. В основной системе актуатор предшествует precision trackpad. Локальные модули диска сохранены | Реальный порядок и наличие клавиатуры до Ly. Список модулей в конфигурации не удостоверяет порядок событий PCI |
| Бинарники | Девять ранее полученных выходов проверены через `nix store verify --sigs-needed 1` с единственным доверенным ключом garage из профиля. У 20 внешних .ko совпадает `7.3.8 SMP preempt mod_unload`. Пути drv/out сверены с исходным состоянием. [Проверка точных выходов](../scripts/checks.nix) | Доступность кеша в момент сборки и фактические depmod/initrd новой машины |
| Wi-Fi | Sequoia, Fiji, включая OTP с точками, NVRAM, CLM, txcap. NetworkManager + iwd, обход WPA выключен. На реальном Mac ранее подтверждены WPA2, iPhone и HTTPS | Ассоциация и передача после каждого сна, на батарее и AC |
| BT | Formosa, отдельная PCI-функция и HCI. Состояние Powered в BlueZ не проверяет обмен с устройством | RTI, HCI, AER, гарнитура и контроллеры после холода и сна |

[Серия wireless](https://github.com/LukeChannings/KaiT2en-NixOS/blob/e70bafc820d7e8e2281a8f2153b59298a2f53740/patches/runtime/wireless/series) включает обработку пропуска D3 ACK без WoWL (0015), выбор канала mailbox (0018), возврат в D0 (0019), восстановление после потери firmware (0020), повторную инициализацию BT после системного сна с потерей firmware (0021), обработку результата регистрации HCI (0024), восстановление ASPM после загрузки firmware (0026) и согласование сна Wi-Fi в простое (0027). На s2idle нельзя переносить выводы о S3. Для сравнения доступны [Wi-Fi PR](https://github.com/t2linux/linux-t2-patches/pull/80), [Bluetooth PR](https://github.com/t2linux/linux-t2-patches/pull/87), [описание отказа HCI](https://github.com/t2linux/kernel/issues/32) и [испытания Omarchy](https://github.com/omacom/omarchy/pull/11536). Серии не считаются взаимозаменяемыми. 34 цикла сторонней 7.2.15 не входят в наш результат.

## Безопасная подготовка и возврат

Команды выполняются в Bash на установленной системе с собственными локальными параметрами, Linux ESP и firmware. При работе с `path:$PWD` файлы вне индекса также доступны Nix. Храните диагностику, архивы и секреты за пределами дерева. Не отправляйте локальные результаты и замыкания с Apple firmware в публичный кеш.

```bash
uname -r
readlink -f /run/booted-system/kernel
readlink -f /run/current-system/kernel
sudo nix-env -p /nix/var/nix/profiles/system --list-generations
for p in /nix/var/nix/profiles/system-*-link /nix/var/nix/profiles/system-profiles/*; do
  test -e "$p/kernel" && printf '%s %s\n' "$p" "$(readlink -f "$p/kernel")"
done
sudo grep -E 'known_good_t2_6_18_35|macbook_suspend_test|6\.18\.35' /boot/grub/grub.cfg
```

Если уже загружен KaiT2en, **не перезаписывайте** `known_good_t2_6_18_35` ссылкой на текущую систему. Если профиля ещё нет, укажите проверенное ранее поколение с 6.18.35 из списка. Проверьте его вручную. Отдельный профиль сохраняет ссылку при очистке поколений.

```bash
read -rp 'Путь проверенного поколения 6.18.35 из списка выше: ' old
profiles=/nix/var/nix/profiles/system-profiles
if [[ $(readlink -f "$old/kernel") == /nix/store/h38jyjhvrhmn0jyf6rf3rg6cxx7h79bd-linux-t2-6.18.35/bzImage && ! -e $profiles/known_good_t2_6_18_35 ]]; then
  sudo install -d "$profiles"
  sudo nix-env --profile "$profiles/known_good_t2_6_18_35" --set "$(readlink -f "$old")"
fi
readlink -f "$profiles/known_good_t2_6_18_35/kernel"
```

Из корня интеграционной копии с проверенными локальными файлами выполните этапы отдельно. [Скрипт](../scripts/build-macbook-suspend-test.sh) и при dry-run предварительно получает бинарники с обязательными подписями, без локальных или удалённых сборщиков и без fallback, удерживает их до конца операции. При ошибке получения остановитесь. Финальная сборка допускает обычные системные компоненты и Niri. При наличии ядра или драйверов среди дериваций к сборке не продолжайте.

```bash
sudo bash scripts/build-macbook-suspend-test.sh --dry-run
sudo bash scripts/build-macbook-suspend-test.sh --build
experimental=$(readlink -f result-macbook-suspend-test)
readlink -f "$experimental/kernel"
find -L "$experimental/kernel-modules/lib/modules" -path '*/updates/kait2en-wireless/*' -print
```

Ожидается `/nix/store/iwhz3dp3zggsp4i62a42rcpp40v1a03b-linux-7.3.8/bzImage`. Только после проверки резерва, Linux ESP и результата владелец может подготовить **следующую** загрузку по [инструкции для GRUB](MACBOOK-SUSPEND.md#сборка-и-загрузка). Новый пункт называется `macbook_wake_v33`. Проверьте оба пункта меню до перезагрузки. Если нет резерва, остановитесь. После неудачного теста выберите `known_good_t2_6_18_35` в GRUB или соответствующую старую генерацию. Чтобы вернуть её по умолчанию после успешного старта, выполните

```bash
good=$(readlink -f /nix/var/nix/profiles/system-profiles/known_good_t2_6_18_35)
if [[ $(readlink -f "$good/kernel") == /nix/store/h38jyjhvrhmn0jyf6rf3rg6cxx7h79bd-linux-t2-6.18.35/bzImage ]]; then
  sudo "$good/bin/switch-to-configuration" boot
fi
```

## Проверка PHY, ввода и сна

Перед первым сном и сразу после каждого цикла выполните один и тот же блок. В отдельной TTY оставьте `sudo udevadm monitor --kernel --udev --subsystem-match=ieee80211 --subsystem-match=bluetooth`. Номер phy и hci может измениться.

```bash
uname -r
cat /sys/power/mem_sleep
for module in brcmfmac hci_bcm4377 apple-t2-bridge apple-t2-vhci-hcd t2hid t2smc t2sbs; do
  modinfo -n "$module"
  modinfo -F vermagic "$module"
done
lsmod | grep -Ei 'apple_bce|t2bce|apple_t2|t2hid|t2sbs|t2smc|t2_.*trackpad'
sudo udevadm settle
for phy in /sys/class/ieee80211/phy*; do
  p="$phy/device"
  [[ $(cat "$p/vendor") == 0x14e4 && $(cat "$p/device") == 0x4488 ]] || continue
  echo "$phy $(readlink -f "$p/driver")"
  cat "$p/power/wakeup" "$p/power_state" "$p/power/runtime_status"
done
cat /sys/power/suspend_stats/{success,fail}
cat /proc/acpi/button/lid/*/state
nmcli -f DEVICE,TYPE,STATE device
sudo curl --interface wlan0 --noproxy '*' -fsS --max-time 15 https://cache.nixos.org/nix-cache-info
sudo journalctl -k -b -o short-monotonic --grep='brcmfmac|hci_bcm4377|AER|DPC|RTI|D3|S3|apple.t2|vhci|t2hid'
```

Если имя Wi-Fi изменилось, подставьте его из nmcli. Нужен вывод хотя бы одного совпавшего PHY с `disabled`. Сравнить сразу, через минуту, после повторного подключения и после следующего сна. [brcmfmac](https://github.com/gregkh/linux/blob/v7.3.8/drivers/net/wireless/broadcom/brcm80211/brcmfmac/pcie.c) включает wake при подготовке firmware до регистрации PHY. При потере firmware и новой регистрации правило применяется снова. В обычном пути без перерегистрации повторного включения на исследованном участке не найдено. Это обработчик событий, внешняя запись после последнего add/change может изменить значение. После повторного наблюдения enabled добавлена [проверка до и после сна](MACBOOK-SUSPEND.md#проверка-причин-пробуждения). [Похожее наблюдение на A2179](https://github.com/omacom/omarchy/issues/19638).

В изолированном тесте udevadm проверены add для phy0 и нового phy2, change для phy2, отсутствие записи для другой функции 14e4:5fa0 и remove. Операция адресует `device/power/wakeup` именно PCI-родителя Wi-Fi. Само правило udev меняет только Wi-Fi. Обработчик systemd отдельно проверяет BT, HID и мыши. Синтетическая проверка не выполняла запись в настоящую sysfs. После двух холодных загрузок проверьте ручной сон и закрытие крышки, разбудите открытием и отдельно кнопкой, проверьте клавиатуру и тачпад. Повторите на AC и батарее, с Wi-Fi, BT-аудио, быстрым повторным закрытием и [длинным замером](MACBOOK-POWER.md). Не выполнять reset, выгрузку или перепривязку драйверов.

## Bluetooth, USB и 8BitDo

```bash
bluetoothctl list
bluetoothctl show
bluetoothctl devices Paired
wpctl status
lsusb -t
lsusb
grep -E 'Name=|Handlers=' /proc/bus/input/devices
modinfo -F alias xpad | grep -i 2dc8
sudo journalctl -b -u bluetooth --no-pager
sudo journalctl -k -b --grep='Bluetooth|hci[0-9]|RTI|AER|PCIe Bus Error|xpad|hid-|xhci|vhci'
```

- Проверить десятисекундное обнаружение (`bluetoothctl --timeout 10 scan on`), подключение уже сопряжённой гарнитуры, воспроизведение в A2DP, затем профиль HFP/HSP и запись микрофона через PipeWire. Возврат в A2DP проверить отдельно. Повторить после S3 без повторного сопряжения, во время трафика по Wi-Fi 2,4 ГГц и при 5 ГГц для контроля. Зафиксировать паузы, смену HCI, тайм-ауты 0xfd98, 0x0c01, RTI, точный BDF и тяжесть AER. Ошибки соседнего моста и отказ командного кольца различаются по времени и PCI-функции.
- Для каждой модели 8BitDo записать режим и VID:PID. По очереди испытать кабель с передачей данных напрямую, USB-приёмник 2,4 ГГц и Bluetooth. USB-приёмник не использует HCI MacBook. При отсутствии в lsusb исследовать кабель, порт, хаб, питание и родителя xHCI/VHCI через `sudo udevadm monitor --kernel --subsystem-match=usb --subsystem-match=input`. Привязка xpad ещё не могла произойти.
- Если USB виден, сверить интерфейс и модуль из lsusb -t. У ядра есть xpad с совпадениями 2dc8 для отдельных XInput-интерфейсов. Поддержка конкретной модели и режима из этого не следует. Проверить HID/D-input и XInput по инструкции устройства, наличие event-узла, события `evtest` и доступ пользователя. Отсутствие js0 само по себе недостаточно. Не навязывать xpad всем 2dc8. Сравнить холодный старт и тот же порт после S3. [Пример отдельного сбоя VHCI](https://github.com/t2linux/kernel/issues/24).

## Остальное оборудование

| Узел | Контроль до сна и после |
|---|---|
| Клавиатура, Fn, жесты | `readlink -e /dev/input/macbook-internal-keyboard`, `systemctl --user status macbook-shortcuts`, отдельно Fn, Fn+F1, Cmd, Ctrl в Kitty, тапы, прокрутка, [проверка Niri](NIRI.md). В эксперименте `t2hid.fnmode=1`. Если имя устройства или код изменился, сначала измерить события |
| Обе подсветки и датчики | t2hid использует имя `:white:kbd_backlight`, скрипт ищет его и `intel_backlight`. Проверить `brightnessctl -l`, F1/2, F5/6, ручной ноль, гашение через 60 с и восстановление 1% после успешного сна. Для максимума 14660 ожидается 147. Световой датчик искать в `/sys/bus/iio/devices/iio:device*/name`. Автоматическую яркость не предполагать |
| Аудио | Через `wpctl status` проверить тихое воспроизведение, левый и правый каналы, запись, подключение и отключение 3,5 мм, маршрутизацию после сна. Не применять усиление, калибровку и готовый DSP только по совпадению имени модели |
| FaceTime, USB, Thunderbolt, монитор | Проверить `ls -l /dev/video* /sys/bus/thunderbolt/devices/`, изображение локально, `lsusb -t`, `niri msg outputs`, подключение и снятие дока, звук и возврат встроенной панели. Наличие модуля не гарантирует работу камеры |
| Охлаждение и питание | `grep . /sys/class/hwmon/hwmon*/{name,temp*_input,fan*_input}`, `grep . /sys/class/power_supply/*/{status,online,capacity}`, зарядка и отключение AC. Проверить температуру под обычной нагрузкой, t2fanrd в профиле выключен. Не менять защиту SMC |

[Профиль Kai для Air](https://github.com/LukeChannings/KaiT2en-NixOS/blob/e70bafc820d7e8e2281a8f2153b59298a2f53740/nix/profiles/macbookair9-1.nix), [документация Kai](https://kait2en.org/documentation.html), [состояние T2 Linux](https://wiki.t2linux.org/state/) и [nixos-hardware](https://github.com/NixOS/nixos-hardware/blob/master/apple/t2/default.nix) описывают разные наборы возможностей. Мы импортируем пакеты ядра и модулей. Полный профиль со своей политикой энергопотребления, вентиляторов, i915/PSR, Thunderbolt, принудительным ASPM, подсветкой, SEP/Touch ID, AVE и модельным DSP не подключён. Для DSP нужны точная разводка каналов, проверка ограничителей, амплитуды, температуры и совместимости штатных защит. Оставлены текущие PipeWire и WirePlumber.

## Смещение Ly

Сравнение Git-снимков с одинаковыми тестовыми дисками. В V3.2 владелец ранее проверял Ly на MacBook. Точный номер исправного поколения в GRUB и его локальные файлы в Git не хранятся.

| Снимок | Ядро | До запуска Ly |
|---|---|---|
| b360c79 (V3.1) | 6.18.35 | Нет отдельного setfont для Ly |
| 9ab5def (V3.2) | 6.18.35 | После vconsole, kbd 2.9.0, Terminus 4.49.1 ter-u32n 16×32 на tty2 |
| c2ca440 macbook | 6.18.35 | Как V3.2 |
| c2ca440 macbook-suspend-test | 7.3.8 | Ожидание i915 до трёх секунд перед тем же setfont. Владелец подтвердил, что сдвиг остался |
| Новый macbook-suspend-test | 7.3.8 | Если активна tty1, chvt на консоль Ly до setfont, без ожидания по таймеру |

Во всех четырёх исходных конфигурациях совпали путь Ly 1.5.0, хеш вычисленных настроек, tty2, общий шрифт LatArCyrHeb-16 и GRUB gfxmodeEfi `1024x768,1280x800,auto`. Разница config.ini в V3.2 сводится к форматированию и комментариям. Изменения параметров ядра в Kai касаются сна и Fn. Реальный режим framebuffer и сетку после загрузки из Git узнать нельзя.

[Ly 1.5.0](https://github.com/fairyglade/ly/blob/v1.5.0/src/main.zig#L400) создаёт TerminalBuffer до [переключения VT](https://github.com/fairyglade/ly/blob/v1.5.0/src/main.zig#L978-L1008). [Расчёт позиции](https://github.com/fairyglade/ly/blob/v1.5.0/src/main.zig#L2257-L2294) учитывает рамку вместе с большими часами. Рамка сама по себе может находиться ниже середины, что не объясняет новый сдвиг вправо. В [fbcon Linux 7.3.8](https://github.com/gregkh/linux/blob/v7.3.8/drivers/video/fbdev/core/fbcon.c) обновление состояния отрисовки в fbcon_do_set_font зависит от con_is_visible. В сравнении с 6.18.35 изменились хранение шрифтов и отрисовка, расчёт сетки по ширине и высоте символов сохранён. Активация до setfont проверяет гипотезу о фоновой консоли. Она не доказывает конкретную регрессию ядра. При другой активной VT новый шаг её не переключает, при ошибке chvt запуск Ly продолжается.

Сравните с тем же монитором без дока и одинаковыми пунктами загрузки из другой TTY, пока ещё виден экран входа. На каждом ядре сохраните фотографию и вывод без личных идентификаторов.

```bash
uname -r
cat /proc/cmdline
systemctl show display-manager -p TTYPath -p ExecStartPre -p After
sudo stty -F /dev/tty2 size
sudo od -An -tu1 -N2 /dev/vcsa2
sudo grep -E 'screen resolution (is|updated to)' /var/log/ly.log | tail -6
sudo showconsolefont -C /dev/tty2 -i
cat /proc/fb /sys/class/graphics/fb0/{name,virtual_size,modes,bits_per_pixel}
cat /sys/class/drm/card*-eDP-*/modes
sudo journalctl -b -o short-monotonic --grep='efi.*fb|simpledrm|i915|fbcon|Console: switching|setfont|vconsole|display-manager|ly.service'
```

В журнале Ly размер записан в порядке столбцы × строки, stty и два первых байта vcsa2 показывают строки и столбцы. В vcsa2 размер ограничен одним байтом на ось. При 2560×1600 и шрифте 16×32 ожидается 160×50. Сравнить начальную и последнюю запись Ly со stty и физическим размером. Если после смены TTY сетка исправляется, отметить момент и сохранить обе фотографии. Проверить именно видимый режим, virtual_size может отличаться от него.

Сопоставить время EFI/simpledrm → i915 → [fbcon](https://docs.kernel.org/fb/fbcon.html) с установкой шрифта и стартом Ly. При одинаковых пикселях и разных строках или столбцах проверить шрифт и смену сетки TTY. При разных пикселях проверить момент смены режима. Если всё совпадает, сравнить округление центра и положение рамки Ly при нечётной сетке. Смена активной TTY тоже способна вызвать перерисовку. Причина пока не локализована. Параметры загрузки и разрешение сохранены.

## Если Kai станет основным

Сначала требуются перечисленные испытания, повторный холодный старт, проверенный резерв GRUB, восстановление BT и отсутствие новых отказов ввода, звука или питания. Затем можно вынести выбор в одну опцию `mySystem.macbook.kernel` с вариантами `t2` (исходное значение) и `kait2en`. Подключать один вариант пакетов и initrd, оставив `hardware.apple-t2` владельцем общих настроек и firmware. Через текущий extendModules выставлять выбор для теста, добавить проверку взаимоисключения драйверов, сохранить предварительное получение точных подписанных путей и отдельный GRUB-профиль. Эта опция пока не добавлена. Для будущего обновления отдельно проверить хрупкую привязку scopedImport к имени каталога series и новую подпись каждого выхода.
