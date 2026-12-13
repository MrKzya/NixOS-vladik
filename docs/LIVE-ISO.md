# NixOS-vladik Live

Портативный образ для ПК и ноутбуков x86_64 с UEFI или Legacy BIOS. Профиль `live` запускает Niri с DankMaterialShell, Vicinae, Kitty, Thunar и Firefox. Приложения и ресурсы оформления входят в образ. Kitty использует существующую тему Kanagawa, Fish — общий `config.fish` и интерактивный промпт Starship. Для сайтов и других сетевых функций нужна сеть.

## Сборка

Собирайте на x86_64 Linux или с настроенным сборщиком x86_64 Linux. Из корня репозитория выполните:

```bash
nix build --dry-run --no-update-lock-file .#nixosConfigurations.live.config.system.build.isoImage
nix build --no-update-lock-file .#nixosConfigurations.live.config.system.build.isoImage
ls -lh result/iso/NixOS-vladik-live-x86_64.iso
```

Команда с Git Flake видит новые файлы после добавления в индекс. Для проверки локальной копии с ещё не добавленными файлами используйте `"path:$PWD#nixosConfigurations.live.config.system.build.isoImage"` вместо аргумента, начинающегося с `.#`.

Образ рассчитан на запись целиком на флешку объёмом 16 ГБ. При выборе устройства сверяйте модель и объём накопителя. Запись образа заменит содержимое выбранной флешки. Фактический размер ISO покажет сборка. Ориентир составляет 2–4 ГБ.

## Загрузка

- **NixOS-vladik Live** читает сжатый системный образ с флешки. Оставляйте флешку подключённой до выключения.
- **NixOS-vladik Live (Copy to RAM)** копирует содержимое ISO в RAM через штатный параметр `copytoram`. После загрузки флешку можно извлечь. Этот режим требует памяти для размера ISO и работающего сеанса. Для первых проб выделите 8 ГиБ и используйте обычный режим на машинах с меньшим объёмом RAM.
- При проблемах с графикой выберите **Options → Disable display-manager**. Можно также добавить `systemd.unit=multi-user.target` к параметрам загрузки. Для перехода в TTY нажмите `Ctrl+Alt+F3`.

При графической загрузке greetd сразу запускает Niri под пользователем `live`. После выхода из Niri можно перейти в TTY через `Ctrl+Alt+F3` и снова запустить `niri-session`. Доступ по SSH отключён. `Super+Enter` открывает Kitty, `Super+E` — Thunar, `Super+B` — Firefox, `Alt+Space` — Vicinae. Wi-Fi также можно подключить из TTY через `nmtui`.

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
