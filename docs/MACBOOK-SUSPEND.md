# Suspend на MacBookAir9,1 с BCM4377b

## Статус V3.3

На MacBookAir9,1 владелец подтвердил стабильный глубокий сон с реализацией c2ca440 на KaiT2en 7.3.8. Политика wake, ядро и модули сохранены. Дальше описаны история диагностики, старое ядро и порядок проверки при регрессии.

## Подтверждённое поведение на 6.18.35

На установленной NixOS с T2 6.18.35 и firmware Sequoia на `wlan0` работают домашний WPA2, точка доступа iPhone и HTTPS. При закрытии крышки блокировка срабатывает. Далее для `deep` и `s2idle` Wi-Fi-функция BCM4377b (`14e4:4488`) не подтверждает переход D3, `brcmf_pcie_pm_enter_D3` возвращает `-EIO`, и ядро отменяет сон. Пара `PM: suspend entry/exit` здесь означает попытку, а не успешный сон. После сбоя Wi-Fi перестаёт подключаться, на этом устройстве его восстанавливает перезагрузка. Bluetooth регистрирует тайм-аут `0xfd98` уже после загрузки и `0x0c01` при попытке сна. Обнаружение контроллера и состояние `Powered: yes` не подтверждают работу HCI. [Код драйвера 6.18.35](https://github.com/gregkh/linux/blob/v6.18.35/drivers/net/wireless/broadcom/brcm80211/brcmfmac/pcie.c)

## Что показало исследование

- **NetworkManager, iwd и BlueZ.** Отключение соединения оставляет PCI-драйвер привязанным и не меняет его callback suspend. Выключение Bluetooth через BlueZ годится для отдельной сравнительной проверки, но не гарантирует остановку зависшего HCI. Перезапуск NetworkManager или iwd может восстановить ассоциацию при живом драйвере, но не сбрасывает зависшее командное кольцо. [Отчёт о командном кольце BCM4377](https://github.com/t2linux/kernel/issues/32)
- **Обход A2179.** На Omarchy с `t2bce` и ядрами 7.2.4–7.2.6 unload Wi-Fi и Bluetooth перед сном и отложенная загрузка давали рабочие циклы. Немедленная загрузка после пробуждения приводила к падению, а первое решение с временным таймером пропускало восстановление при быстром повторном закрытии крышки. Именованный юнит устранил гонку таймера. Авторы также нашли случай, когда BlueZ показывал включённый, но не отвечающий контроллер, и заменили проверку обращением к HCI через `btmgmt`. Даже в этой версии запись в sysfs при перепривязке могла блокироваться в ядре. [Исходники обхода](https://github.com/austinsomer/omarchy-a2179-t2-bluetooth-suspend-fix/tree/95aa24e) · [Место исправления гонки](https://github.com/austinsomer/omarchy-a2179-t2-bluetooth-suspend-fix/commit/cbef944c21eccbf15727d0df4286c54bfe3a5428) · [Отчёт Omarchy](https://github.com/omacom/omarchy/issues/11264)
- **Открытый PR Omarchy.** Подготовку радиомодулей вынесли перед `sleep.target`: внутри штатного sleep-hook пользовательские процессы уже заморожены. Добавили обработку отказа подготовки и ожидание PCI D0, поскольку ранний probe уже приводил к падению. На MacBookAir9,1 с 7.2.15 одна из версий обхода прошла тесты от сети, но оставляла радиомодуль недоступным после сна от аккумулятора. В обсуждении отдельно отслеживают преждевременное пробуждение от Wi-Fi PCI wake. [Код PR](https://github.com/omacom/omarchy/pull/11536/files) · [История испытаний](https://github.com/omacom/omarchy/pull/11536) · [Цикл пробуждения от Wi-Fi](https://github.com/omacom/omarchy/issues/19638)
- **Отличие apple-bce.** На том же MacBookAir9,1 с `apple-bce` 6.17.7 комбинация выгрузки Wi-Fi и `deep` приводила к жёсткой перезагрузке. Более новый `t2bce` с Wi-Fi-only обходом успешно проходил S3. В другом отчёте повторный probe BCM4377 вне PCI D0 жёстко зависал. Чтение `power_state` помогает отбраковать устройство вне D0, но представляет собой снимок состояния и не гарантирует безопасный probe или выгрузку. Тайм-аут systemd ограничивает ожидание процесса, но не отменяет запись, застрявшую в ядре. Параметры `pcie_ports`, D3cold, `pm_async` и принудительный переход на `s2idle` отсюда не переносятся. [Сравнение стеков Omarchy](https://github.com/omacom/omarchy/pull/9830) · [Обсуждение сна](https://github.com/omacom/omarchy/discussions/4695) · [Риск probe вне D0](https://github.com/t2linux/kernel/issues/32)
- **Systemd.** В systemd 262 `systemd-suspend.service` идёт после `sleep.target`, а `suspend.target` — после завершения службы. Подготовка перед `sleep.target` могла бы закончиться до вызова драйвера, а `ExecStopPost` — запустить очистку и при отказе. Это не меняет D3 callback и не защищает от зависания внутри PCI. `ExecStartPost` существующего юнита подсветки следует за успешным `ExecStart`, поэтому непригоден как место восстановления после неудачного сна. Новых служебных юнитов, reset или перепривязок не требуется для сравнительной проверки. [Порядок systemd-suspend.service](https://github.com/systemd/systemd/blob/v262/units/systemd-suspend.service.in) · [Порядок suspend.target](https://github.com/systemd/systemd/blob/v262/units/suspend.target) · [Семантика ExecStartPost и ExecStopPost](https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html)

## Исправление в ядре

Коммит `6f88e6ebdc1a` позволяет завершить suspend при пропущенном D3 ACK, если Wake-on-WLAN выключен. Для BCM4377 этого недостаточно: живые PCI-регистры после пробуждения могут маскировать потерю firmware. Серия Wi-Fi для T2 переносит команды mailbox на control ring при отсутствии соответствующего флага, исправляет порядок D0, повторно инициализирует устройство после S3 и устраняет ожидание TX-статуса от недоступной firmware. Для Bluetooth рассматривается отдельная серия с повторной инициализацией после S3 и восстановлением ASPM после загрузки firmware. В экспериментальной сборке T2 7.2.15 на MacBookAir9,1 с патчами Wi-Fi и Bluetooth и дополнительным патчем wake тестировщик подтвердил восстановление Wi-Fi в 34 циклах S3, в том числе в девяти от аккумулятора. Два T2 PR остаются открытыми. Тайм-аут HCI при холодной загрузке надо проверять отдельно. Для будущего теста подходит готовое подписанное ядро с проверенным набором этих патчей и соответствующими модулями. Проверять его следует в отдельном поколении или T2 Live с рабочим поколением 6.18.35 для отката. [Коммит D3 ACK](https://github.com/torvalds/linux/commit/6f88e6ebdc1a) · [Серия Wi-Fi T2](https://lists.openwall.net/linux-kernel/2026/11/27/2489) · [Серия Bluetooth BCM4377](https://lore-kernel.gnuweeb.org/linux-bluetooth/20261208114537.148960-2-dev%40deq.rocks/T/) · [T2 PR о перезагрузке firmware Wi-Fi](https://github.com/t2linux/linux-t2-patches/pull/80) · [T2 PR о Bluetooth](https://github.com/t2linux/linux-t2-patches/pull/87) · [T2 Live ISO](https://github.com/t2linux/nixos-t2-iso)

## Сравнительный тест с тем же ядром

На 6.18.35 нет подтверждённого безопасного автоматического обхода. Для изоляции сбоя доступна существующая опция `mySystem.macbook.blacklistBroadcomWifi`. Она исключает автозагрузку модуля Wi-Fi при старте и не трогает драйвер в уже запущенной системе. На время теста Wi-Fi будет недоступен. Если тестовый сон проходит, это подтверждает связь с Wi-Fi-драйвером на этой конфигурации, но не проверяет восстановление Wi-Fi.

1. В рабочем поколении установите соединение и проверьте HTTPS через `wlan0`. Сохраните работу и оставьте Ethernet под рукой. В Bash снимите исходные показатели и запустите ручной suspend.

```bash
since=$(date -Is)
nmcli -f DEVICE,TYPE,STATE device
sudo curl --interface wlan0 --noproxy '*' -fsS --max-time 15 https://cache.nixos.org/nix-cache-info
cat /sys/power/mem_sleep
cat /sys/power/suspend_stats/{success,fail,last_failed_dev,last_failed_errno}
sudo systemctl suspend
```

2. После возвращения или сообщения об ошибке в той же оболочке снимите счётчики и журнал. Запись об ошибке и рост `fail` важнее возврата команды `systemctl suspend`, которая ставит операцию в очередь. Если Wi-Fi недоступен, снимите журнал до перезагрузки. После жёсткого сбоя попробуйте тот же запрос для `-b -1`, если журнал предыдущей загрузки сохранился.

```bash
cat /sys/power/suspend_stats/{success,fail,last_failed_dev,last_failed_errno}
sudo journalctl -b -k --since "$since" |
  grep -Ei 'PM:|brcmfmac|hci_bcm4377|Bluetooth: hci|apple-bce|AER|DPC'
sudo journalctl -b -u systemd-suspend.service --since "$since" --no-pager
nmcli -f DEVICE,TYPE,STATE device
sudo curl --interface wlan0 --noproxy '*' -fsS --max-time 15 https://cache.nixos.org/nix-cache-info
```

3. Если нужен контрольный тест, добавьте `mySystem.macbook.blacklistBroadcomWifi = true;` в имеющийся локальный модуль. Сохраните firmware, имя пользователя и настройки ESP. Проверьте план, затем установите поколение на следующую загрузку. В плане ядро должно браться из store или кеша. Если `linux-t2-6.18.35.drv` указан среди дериваций к сборке, остановитесь на сухом прогоне. Команды выполняются из корня рабочей копии.

```bash
sudo nixos-rebuild dry-build --no-update-lock-file --flake "path:$PWD#macbook"
sudo nixos-rebuild boot --no-update-lock-file --flake "path:$PWD#macbook"
```

Перезагрузитесь, убедитесь через `lsmod`, что `brcmfmac` не загружен, и повторите ручной тест со счётчиками. При повторном отказе или зависании переходите к разбору журнала. Для отката загрузите предыдущее поколение из GRUB и уберите строку `blacklistBroadcomWifi` из локального модуля.

## Критерии аппаратной проверки готового исправления

1. Wi-Fi с `iwd` до сна и HTTPS через `wlan0`.
2. Ручной suspend и пробуждение с увеличением `success` без D3-ошибки.
3. Автоматическое подключение к сохранённой сети и повторный HTTPS без перезапуска NetworkManager.
4. Сон по крышке, затем несколько циклов, включая быстрое повторное закрытие.
5. Bluetooth-сканирование и работа сопряжённого устройства. Сверить тайм-ауты HCI в журнале до и после сна.
6. Клавиатура, тачпад, Fn, звук и подсветка после пробуждения.
7. Повторить от аккумулятора и от зарядки. Измерять расход аккумулятора отдельно на подтверждённом длинном цикле сна, записав заряд и длительность до и после.

## Экспериментальное поколение KaiT2en 7.3.8

В ветке `macbook-kernel-experiment` профиль `macbook-suspend-test` использует бинарное ядро KaiT2en и согласованные модули из ревизии `e70bafc820d7e8e2281a8f2153b59298a2f53740`. Он переиспользует локальный модуль MacBook, прошивки Sequoia, разметку и настройки GRUB. Профиль `macbook` по-прежнему использует 6.18.35. В эксперименте сохранены настройки PipeWire и WirePlumber. Профиль DSP, установка firmware и остальные службы KaiT2en не подключены. [Исходники KaiT2en](https://github.com/LukeChannings/KaiT2en-NixOS) · [Манифест патчей Wi-Fi и Bluetooth](https://raw.githubusercontent.com/LukeChannings/KaiT2en-NixOS/e70bafc820d7e8e2281a8f2153b59298a2f53740/patches/runtime/wireless/series)

### Результаты на MacBookAir9,1

На физическом MacBook ядро 7.3.8 загрузилось с `brcmfmac` и `hci_bcm4377` из `updates/kait2en-wireless`. Wi-Fi восстанавливался после S3, датчик крышки работал, ошибок D3 в испытании не было. При закрытой крышке Mac сначала просыпался сам. После ручной записи `disabled` в PCI `power/wakeup` функции Wi-Fi сон по крышке заработал. По итогам теста ядро показало `success=4` и `fail=0`.

В следующем замере владелец снова увидел `0000:73:00.0 enabled` и самопробуждение. В [brcmf_pcie_attach](https://github.com/gregkh/linux/blob/v7.3.8/drivers/net/wireless/broadcom/brcm80211/brcmfmac/pcie.c#L715-L726) есть `device_wakeup_enable` до brcmf_attach, вызов виден и в контексте патча Kai 0017. udev реагирует на add/change PHY. Более позднюю запись без события PHY он не заметит. По одиночному снимку нельзя определить последнего писателя или источник IRQ. [Linux различает разрешение и фактическое событие](https://docs.kernel.org/driver-api/pm/devices.html).

Только в `macbook-suspend-test` существующий systemd-suspend запускает [проверку](../scripts/macbook-wake.sh) перед сном и после успешного возврата. Она читает результат записи, сохраняет в журнале состояние до и после и оставляет доступным сон при ошибке. Проверяются точные пары PCI ID и драйвера Wi-Fi и BT, отдельная HID-функция t2_precision_trackpad и одноинтерфейсные USB-мыши протокола Boot. При отсутствии собственного wake-файла запрет на родителя не переносится. У составной клавиатуры и тачпада могут быть общие USB, VHCI и T2. Они, xHCI, PCI-мосты, составные приёмники, крышка и кнопка питания остаются доступны. В вычисленных NixOS-таймерах Kai не найдено WakeSystem=true. Чужие будильники RTC и таймеры приложений не сбрасываются. DPMS и блокировка не вызывают этот обработчик.

### Проверка причин пробуждения

До и после сна запишите вывод. Встроенную клавиатуру сопоставьте с обработчиками event по имени и ссылке. В списке путей проверьте общих предков. Если у устройства нет собственного wake-файла, разделить источники на этом уровне нельзя.

```bash
readlink -e /dev/input/macbook-internal-keyboard
for e in /sys/class/input/event*; do
  echo "${e##*/} $(cat "$e/device/name") $(readlink -f "$e/device")"
done
cat /proc/acpi/button/lid/*/state /sys/power/mem_sleep
grep . /sys/class/rtc/rtc*/wakealarm /sys/power/pm_wakeup_irq
systemctl list-timers --all
sudo journalctl -b -u systemd-suspend --no-pager
sudo journalctl -kb --grep='PM:|S3|wakeup|brcmfmac|hci_bcm4377|AER|D3'
sudo cat /sys/kernel/debug/wakeup_sources
```

Сверьте прирост wakeup_count, IRQ с /proc/interrupts и метки времени. Файлы могут отсутствовать. Строка `T2 wake pre … enabled -> disabled` подтверждает позднюю коррекцию. `post … enabled -> disabled` показывает изменение к моменту возврата, которое могло произойти уже при resume. Отсутствие строки для Wi-Fi требует проверки драйвера и наличия файла. При повторном самопробуждении с pre=disabled сохраните журнал до следующего сна. Проверяйте таймер через `systemctl show ИМЯ.timer -p WakeSystem`, не переключайте вслепую /proc/acpi/wakeup.

После загрузки обновлённого экспериментального поколения проверьте состояние в Bash. Повторите команды после ручного S3 и сна по крышке, затем ещё раз после следующего цикла. Если при восстановлении firmware появится новый PHY, у его родительской PCI-функции снова должно быть `disabled`. Для проверки повторной инициализации используйте штатный цикл S3.

```bash
for phy in /sys/class/ieee80211/phy*; do
  pci="$phy/device"
  [[ $(cat "$pci/vendor" 2>/dev/null) == 0x14e4 &&
     $(cat "$pci/device" 2>/dev/null) == 0x4488 ]] || continue
  printf '%s %s\n' "${phy##*/}" "$(cat "$pci/power/wakeup")"
done
cat /sys/power/suspend_stats/{success,fail}
```

### Смещение интерфейса Ly

Ly рисует интерфейс в виртуальной консоли. Вычисление обоих профилей показывает один пакет Ly 1.5.0, один `config.ini`, тот же шрифт и `/dev/tty2`. При переходе между 6.18.35 и 7.3.8 возможна другая геометрия консоли после переключения EFI framebuffer на i915. Для проверки сравните размер TTY, имя и размер framebuffer и порядок событий в журнале обоих поколений. Если размер совпадает, сравните, появляется ли сдвиг сразу или после переключения TTY. [Описание Ly](https://github.com/fairyglade/ly) · [Документация Linux по fbcon](https://docs.kernel.org/fb/fbcon.html)

```bash
tty_path=$(systemctl show display-manager.service -p TTYPath --value)
if [[ -n $tty_path ]]; then sudo stty -F "$tty_path" size; fi
cat /sys/class/graphics/fb0/{name,virtual_size}
journalctl -b -k | grep -Ei 'simpledrm|i915|fbcon|Console: switching'
```

### Сборка и загрузка

В Bash из корня проекта на установленном Mac с локальными параметрами и прошивкой. Перенесите все изменения, включая новые файлы. Сначала [проверьте резерв 6.18.35](MACBOOK-AUDIT.md#безопасная-подготовка-и-возврат). Не записывайте туда текущее поколение Kai. Тест использует отдельное имя, прежний macbook_suspend_test остаётся на месте. Сверьте, что патч Niri активен, а в плане нет сборки ядра или драйверов.

```bash
(
  set -eu
  cfg="path:$PWD#nixosConfigurations.macbook-suspend-test.config"
  test "$(nix eval --no-update-lock-file --json "$cfg.mySystem.macbook.adjacentSwipe.enable")" = true
  sudo bash scripts/build-macbook-suspend-test.sh --dry-run
)
```

Если опция выключена, см. [Niri](NIRI.md#горизонтальный-свайп). При ошибке получения остановитесь. Скрипт получает девять выходов с обязательной проверкой подписей, отключёнными сборщиками и fallback, удерживает их от GC во время сборки системы. Niri, initrd и окружение могут собираться локально. После успешной проверки плана выполните отдельно

```bash
(
  set -eu
  profiles=/nix/var/nix/profiles/system-profiles
  good="$profiles/known_good_t2_6_18_35"
  test "$(readlink -e "$good/kernel")" = /nix/store/h38jyjhvrhmn0jyf6rf3rg6cxx7h79bd-linux-t2-6.18.35/bzImage
  sudo bash scripts/build-macbook-suspend-test.sh --build
  test "$(readlink -e result-macbook-suspend-test/kernel)" = /nix/store/iwhz3dp3zggsp4i62a42rcpp40v1a03b-linux-7.3.8/bzImage
  find -L result-macbook-suspend-test/kernel-modules/lib/modules -path '*/updates/kait2en-wireless/*' -print
)
```

Проверьте наличие brcmfmac и hci_bcm4377. Только затем подготовьте следующую загрузку. Система проверяет Linux ESP перед обновлением GRUB. Команда boot оставляет работающую систему без переключения.

```bash
(
  set -eu
  profiles=/nix/var/nix/profiles/system-profiles
  test "$(readlink -e "$profiles/known_good_t2_6_18_35/kernel")" = /nix/store/h38jyjhvrhmn0jyf6rf3rg6cxx7h79bd-linux-t2-6.18.35/bzImage
  experimental=$(readlink -e result-macbook-suspend-test)
  test "$(readlink -e "$experimental/kernel")" = /nix/store/iwhz3dp3zggsp4i62a42rcpp40v1a03b-linux-7.3.8/bzImage
  sudo nix-env --profile "$profiles/macbook_wake_v33" --set "$experimental"
  sudo "$experimental/bin/switch-to-configuration" boot
  sudo grep -F known_good_t2_6_18_35 /boot/grub/grub.cfg
  sudo grep -F macbook_wake_v33 /boot/grub/grub.cfg
)
```

При любой ошибке не перезагружайтесь. Убедитесь в наличии обоих пунктов. После сохранения работы выполните `sudo systemctl reboot` и выберите macbook_wake_v33 в GRUB.

После ручной перезагрузки проверьте версию и фактически выбранные драйверы.

```bash
uname -r
lsmod | grep -E 'apple_t2|t2hid|t2_precision_trackpad|brcmfmac|hci_bcm4377'
modinfo -n brcmfmac
modinfo -n hci_bcm4377
cat /sys/power/mem_sleep
```

Оба радиодрайвера должны выбираться из `updates/kait2en-wireless`. Проверьте клавиатуру и тачпад уже при загрузке, затем Fn, Command, подсветку, динамики, микрофон, Wi-Fi через iwd и сканирование Bluetooth. После проверки обычной работы выполните аппаратную последовательность выше. Отдельно повторите сон с активным Bluetooth-аудио и сон от батареи с закрытой крышкой. При закрытой крышке Mac должен оставаться в S3 до открытия. Проверьте Bluetooth также после холодного старта из-за известного тайм-аута HCI `0xfd98`.

Для отката выберите в GRUB профиль `known_good_t2_6_18_35` или прежний пункт в **NixOS - All configurations**. Чтобы снова сделать 6.18.35 загрузкой по умолчанию, выполните команды ниже после запуска рабочего поколения.

```bash
uname -r
known_good=$(readlink -f /nix/var/nix/profiles/system-profiles/known_good_t2_6_18_35)
sudo "$known_good/bin/switch-to-configuration" boot
```
