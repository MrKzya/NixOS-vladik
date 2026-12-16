# NixOS-vladik Live

Портативный образ для ПК и ноутбуков x86_64 с UEFI или Legacy BIOS. Профиль `live` запускает Niri с DankMaterialShell, Vicinae, Kitty, Thunar и Firefox. Приложения и ресурсы оформления входят в образ. Kitty использует существующую тему Kanagawa, Fish — общий `config.fish` и интерактивный промпт Starship. Для сайтов и других сетевых функций нужна сеть.

## Сборка

Собирайте на x86_64 Linux или с настроенным сборщиком x86_64 Linux. Из корня репозитория выполните:

```bash
nix build --dry-run --no-update-lock-file .#nixosConfigurations.live.config.system.build.isoImage
nix build --no-update-lock-file .#nixosConfigurations.live.config.system.build.isoImage
ls -lh result/iso/NixOS-vladik-live-x86_64.iso
```

Команда с Git Flake видит новые файлы после добавления в индекс. Только для изолированной копии без личных файлов и локальных прошивок можно использовать `"path:$PWD#nixosConfigurations.live.config.system.build.isoImage"` вместо аргумента, начинающегося с `.#`.

Образ рассчитан на запись целиком на флешку объёмом 16 ГБ. При выборе устройства сверяйте модель и объём накопителя. Запись образа заменит содержимое выбранной флешки. Фактический размер ISO покажет сборка. Ориентир составляет 2–4 ГБ.

## Загрузка

- **NixOS-vladik Live** читает сжатый системный образ с флешки. Оставляйте флешку подключённой до выключения.
- **NixOS-vladik Live (Copy to RAM)** копирует содержимое ISO в RAM через штатный параметр `copytoram`. Перед извлечением обязательно проверьте монтирования по инструкции ниже. Этот режим требует памяти для размера ISO и работающего сеанса. Для первых проб выделите 8 ГиБ и используйте обычный режим на машинах с меньшим объёмом RAM.
- При проблемах с графикой выберите **Options → Disable display-manager**. Можно также добавить `systemd.unit=multi-user.target` к параметрам загрузки. Для перехода в TTY нажмите `Ctrl+Alt+F3`.

При графической загрузке greetd сразу запускает Niri под пользователем `live`. У пользователя live нет пароля, доступ через локальные TTY и sudo открыт. Пользуйтесь системой только под физическим контролем. После выхода из Niri можно перейти в TTY через `Ctrl+Alt+F3` и снова запустить `niri-session`. Доступ по SSH отключён. `Super+Enter` открывает Kitty, `Super+E` — Thunar, `Super+B` — Firefox, `Alt+Space` — Vicinae. Wi-Fi также можно подключить из TTY через `nmtui`.

Корень системы и запись в Nix Store размещаются в RAM. Постоянное хранилище, автоматическое монтирование внутренних дисков и использование дискового swap отключены. Настройки и файлы сеанса исчезают при перезагрузке.

## Проверка в QEMU

Для графического сеанса используйте QEMU с поддержкой GTK, OpenGL и VirGL. Команда загружает образ как USB-устройство только для чтения, без сетевого адаптера и постоянного диска. [Графические устройства QEMU](https://www.qemu.org/docs/master/system/devices/virtio/virtio-gpu.html)

```bash
iso="$PWD/result/iso/NixOS-vladik-live-x86_64.iso"
qemu-system-x86_64 -machine q35 -m 8192 -smp 4 -nic none \
  -display gtk,gl=on -vga none -device virtio-vga-gl \
  -device qemu-xhci -drive "if=none,id=live,format=raw,readonly=on,file=$iso" \
  -device usb-storage,drive=live,bootindex=1
```

Для UEFI добавьте `-bios /путь/к/OVMF.fd`, используя файл объединённой прошивки OVMF для x86_64. Для проверки выберите каждый пункт меню отдельно. В сеансе проверьте запуск Firefox, Kitty и Thunar через Vicinae без сети. Команды `findmnt /iso` и `lsblk -o NAME,TYPE,FSTYPE,MOUNTPOINTS` показывают источник ISO и смонтированные устройства. В Copy to RAM у `/iso` должен быть тип `tmpfs`.

В Kitty команда `status fish-path` покажет путь к Fish, а `type -q starship` проверит наличие Starship. `Alt+Space` открывает и закрывает Vicinae с темой Kanagawa. Состояние фонового сервера видно в `systemctl --user status vicinae.service`.

`Oboi.jpg` в репозитории однотонный, поэтому по виду рабочий фон невозможно отличить от заливки того же цвета. Проверьте путь, который видит DMS:

```bash
dms ipc call wallpaper get
readlink -f "$HOME/.local/share/wallpapers/Oboi.jpg"
```

Обе команды должны указывать на один и тот же `nixos-vladik-wallpaper.jpg` в `/nix/store`. [Состояние сеанса DMS 2.1.2](https://github.com/duxlabs-dev/dux-shell/blob/v2.1.2/quickshell/Common/SessionData.qml)

## Графика

Live использует драйверы ядра, Mesa и перераспространяемый firmware, в том числе для Intel и AMD. Аппаратное ускорение RTX 5070 Ti в базовом образе требует проверки. Закреплённый Nixpkgs содержит драйвер NVIDIA 595.112.07, в списке устройств которого есть RTX 5070 Ti. Его можно оценить отдельно с открытым модулем ядра NVIDIA и графической частью NVIDIA. Эта конфигурация не входит в универсальный образ. [Список устройств NVIDIA 595.112.07](https://www.nvidia.com/en-us/drivers/details/283733/) · [Открытые модули NVIDIA](https://github.com/NVIDIA/open-gpu-kernel-modules)

## Приёмка интеграционного образа

Ранее владелец собрал исходную ветку за 4 мин 19 с. Образ занимал 3,2 ГиБ, в одном запуске потребление памяти составляло около 794 МБ. Проверялись загрузка с 4 ГиБ и графический вход QEMU с virtio-vga-gl, Niri, DMS и Kitty. Эти числа не являются замером новой сборки с изменённым патчем.

[ISO-модуль закреплённого Nixpkgs](https://github.com/NixOS/nixpkgs/blob/2786a2a72088ecf32aea5b3ec52099e6a7cff78f/nixos/modules/installer/cd-dvd/iso-image.nix) формирует меню GRUB и Syslinux. В дополнение к двум основным вариантам доступны штатные Options. При `copytoram` служба initrd копирует содержимое файловой системы ISO в tmpfs перед монтированием squashfs. При нехватке RAM возможны отказ initrd или OOM сеанса. Автоматического перехода в обычный режим нет. Перезагрузитесь с подключённой флешкой и выберите обычный режим.

Из чистого checkout на x86_64 Linux можно получить пути к QEMU и UEFI через закреплённые пакеты. Для UEFI добавьте `-bios "$ovmf/FV/OVMF.fd"` к команде выше. Для Legacy BIOS запустите её без этого параметра.

```bash
ovmf=$(nix build --no-update-lock-file --no-link --print-out-paths .#nixosConfigurations.vm.pkgs.OVMF.fd)
export ovmf
nix shell .#nixosConfigurations.vm.pkgs.qemu -c bash
```

В каждом режиме внутри Live проверьте

```bash
cat /proc/cmdline
findmnt /iso
findmnt /
findmnt /nix/store
lsblk -o NAME,TRAN,TYPE,SIZE,FSTYPE,RO,MOUNTPOINTS
swapon --show
free -h
systemctl --failed
systemctl --user --failed
systemctl --user is-active niri dms vicinae
niri msg outputs
lspci -k
nmcli device
bluetoothctl show
wpctl status
```

- В Copy to RAM требуются `copytoram`, tmpfs на /iso и отсутствие монтирований и swap с USB. Дополнительно проверьте `losetup -l` и `findmnt -rn -o SOURCE,TARGET`. Пока устройство используется либо источник неясен, оставьте его подключённым. В QEMU попробуйте извлечение виртуального носителя после проверки. Затем откройте ранее не запускавшиеся программы без сети. В обычном режиме USB нужен до выключения.
- Проверьте другой компьютер без автоматического монтирования его томов. Не открывайте их в Thunar. Создайте тестовый файл только в домашнем каталоге live, после перезапуска он должен исчезнуть. Проверьте TTY, перезапуск, холодный старт с USB 2.0, время до рабочего стола и остаток доступной памяти. Сравните минимум 4/8 ГиБ в VM. Для USB 2.0 скорость контроллера и чтение всего образа заранее могут сделать Copy to RAM медленнее при старте.
- ThinkPad и основной ПК проверять отдельно. Для каждого чипа записать драйвер из lspci, выводы Niri, тест ускорения, внешний экран, Wi-Fi, Ethernet, Bluetooth, звук и [общие клавиши](NIRI.md). Запуск Firefox и локальной страницы проверить также с отключённой сетью. Удачный VirGL не проверяет Intel, AMD и RTX на физическом GPU.
- Перед распространением проверить фактическое содержимое образа и список пакетов. В вычисленном профиле отключены SSH, udisks2, GPT automount, RAID и дисковый swap. Нет пароля от QEMU-профиля, личной учётной записи, подключённых ключей или модуля прошивок MacBook. У автоматического входа нет защиты от локального доступа.
- Оценивать размер по готовому ISO и замыканию `nix path-info -Sh .#nixosConfigurations.live.config.system.build.toplevel`. Перед исключением крупных библиотек проверить `nix why-depends`. Сравнить время старта и размер при другом уровне zstd в отдельном эксперименте. Пока сохранены zstd 6, драйверы, firmware, GTK/Qt, значки и шрифты. Размер загрузок сухого плана не предсказывает размер сжатого образа.
