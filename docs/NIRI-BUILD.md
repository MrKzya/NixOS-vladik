# Отдельная сборка Niri для MacBook

На ПК нужен x86_64 Linux с Nix и поддержкой flakes. На Windows в PowerShell выполните `wsl --install -d Ubuntu`, после перезапуска проверьте `wsl -l -v`. Для существующей Ubuntu при необходимости выполните `wsl --set-version Ubuntu 2`. Дальше работайте в Bash внутри WSL2, храните проект и ключи в Linux-домашнем каталоге. Установите [Nix](https://nixos.org/download/) для Linux, при многопользовательской установке проверьте работу systemd и nix-daemon. [Установка WSL](https://learn.microsoft.com/windows/wsl/install) · [systemd в WSL](https://learn.microsoft.com/windows/wsl/systemd).

## Какие файлы нужны

На ПК используйте чистую копию той же ревизии со всеми изменениями. Для незакоммиченных изменений поверх c2ca440 можно применить проверенный патч в отдельной чистой копии командой `git apply --check /путь/к/патчу`, затем `git apply /путь/к/патчу`. После публикации достаточно чистой копии соответствующего коммита. Не копируйте рабочую папку установленной машины. В частности, не передавайте hosts/*/*.local.nix, firmware, образы дисков, ключи или результаты диагностики. Вариант `path:$PWD` на ПК используйте только в чистом каталоге. Достаточно исходников проекта, его flake.lock и патча. При отсутствии локальных файлов собирайте пакет напрямую, без вычисления всей системы.

## Сборка на ПК

Команды выполняются из корня проекта в одной сессии Bash. При необходимости включите `experimental-features = nix-command flakes` в конфигурации Nix. Распараллеливание можно ограничить через `--cores N`. Сначала посмотрите план, затем собирайте. Для данного lock у Niri два выхода. Суффикс `^*` включает документацию, которую может запросить NixOS.

```bash
set -euo pipefail
test "$(uname -m)" = x86_64
nix --version
pkg="path:$PWD#packages.x86_64-linux.niri-macbook"
drv=$(nix eval --raw --no-update-lock-file "$pkg.drvPath")
echo "$drv"
nix build --dry-run --no-update-lock-file "$pkg^*"
```

В плане допустимы только Niri и зависимости его сборки. При появлении T2 или firmware остановитесь и проверьте выбранный атрибут.

```bash
work=$(mktemp -d "$HOME/niri-export.XXXXXXXX")
nix build --no-update-lock-file -L --out-link "$work/result" --print-out-paths "$pkg^*" > "$work/paths"
mapfile -t outputs < "$work/paths"
test "${#outputs[@]}" -eq 2
printf '%s\n' "${outputs[@]}"
```

## Подписанный перенос

Один раз создайте отдельный ключ на доверенном ПК. Приватный ключ храните вне Git, рабочего каталога, экспортируемого кеша и сетевых папок. Не подписывайте выходы с непроверенного ПК. Подпись распространяется на все экспортируемые зависимости.

```bash
umask 077
keydir="$HOME/.config/niri-signing"
mkdir -p "$keydir"
if [[ ! -e "$keydir/private" ]]; then
  ( set -C; nix key generate-secret --key-name niri-pc-1 > "$keydir/private" )
fi
nix key convert-secret-to-public < "$keydir/private" > "$keydir/public"
cat "$keydir/public"
mkdir "$work/cache"
nix copy --to "file://$work/cache?secret-key=$keydir/private" "${outputs[@]}"
nix store verify --store "file://$work/cache" --recursive --sigs-needed 1 \
  --option trusted-public-keys "$(cat "$keydir/public")" "${outputs[@]}"
echo "$work/cache"
```

Перенесите **только каталог cache** из последней строки в новый каталог на MacBook через USB или SSH, например `scp -r "$work/cache" user@macbook:~/niri-cache`. Если каталог назначения уже существует, используйте новое имя. Публичный ключ сверьте по независимому каналу непосредственно с экраном ПК. На MacBook в Bash из корня установленного проекта выполните следующие команды. Введите публичную строку целиком. Сверьте drv с напечатанным на ПК. Пути импорта вычисляются локально, список из кеша не используется.

```bash
set -euo pipefail
pkg="path:$PWD#packages.x86_64-linux.niri-macbook"
used="path:$PWD#nixosConfigurations.macbook-suspend-test.config.programs.niri.package"
drv=$(nix eval --raw --no-update-lock-file "$pkg.drvPath")
test "$drv" = "$(nix eval --raw --no-update-lock-file "$used.drvPath")"
echo "$drv"
read -rp 'Полный drvPath с ПК ' expected
test "$drv" = "$expected"
read -rp 'Проверенный открытый ключ niri-pc-1 ' pub
[[ $pub =~ ^niri-pc-1:[A-Za-z0-9+/]{43}=$ ]]
cache="file://$HOME/niri-cache"
outputs=()
for output in out doc; do
  outputs+=("$(nix eval --raw --no-update-lock-file "$pkg.$output.outPath")")
done
nix store verify --store "$cache" --recursive --sigs-needed 1 \
  --option trusted-public-keys "$pub" "${outputs[@]}"
sudo nix copy --from "$cache" --option require-sigs true \
  --option extra-trusted-public-keys "$pub" "${outputs[@]}"
nix build --no-update-lock-file --max-jobs 0 --builders "" --offline \
  --out-link "$HOME/result-niri-macbook" "$pkg^*"
sudo bash scripts/build-macbook-suspend-test.sh --dry-run
```

При ошибке не отключайте проверку подписей. Отсутствующие выходы, изменение патча или lock требуют повторного сравнения. Проверка подписей всего кеша перед импортом важна и при запуске от root. Для уже имеющихся в локальном store зависимостей Nix может сохранить их исходные подписи. Последняя сборка Niri без сети и сборщиков подтверждает наличие обоих выходов. В плане поколения не должно быть локальной сборки Niri, ядра или его модулей. Далее используйте [защищённую сборку поколения](MACBOOK-SUSPEND.md#сборка-и-загрузка). Ссылки результата сохраняйте до завершения сборки.

[Копирование в Nix](https://nix.dev/manual/nix/stable/command-ref/new-cli/nix3-copy) · [файловый кеш и secret-key](https://nix.dev/manual/nix/stable/store/types/local-binary-cache-store) · [проверка подписей](https://nix.dev/manual/nix/stable/command-ref/new-cli/nix3-store-verify).

## Альтернатива через SSH

Для регулярной сборки можно использовать [удалённый сборщик Nix](https://nix.dev/manual/nix/stable/advanced-topics/distributed-builds). Требуется доверенный ПК с Nix в PATH неинтерактивной SSH-сессии, выделенная учётная запись с правом удалённой сборки и проверенный SSH host key. В многопользовательской установке подключается локальный nix-daemon, обычно от root. На ПК право trusted-users равносильно административному доступу к Nix, не выдавайте его обычным или общим аккаунтам. Если этих условий нет, используйте файловый кеш. Удалённая сборка предполагает доверие машине и SSH, она не заменяет проверку переносимого кеша.

На MacBook укажите реальный адрес и путь к выделенному SSH-ключу сборщика. Сначала проверьте соединение и отпечаток ключа сервера. Передавайте только цель Niri. Не задавайте глобальные builders для всего поколения.

```bash
remote=builder@linux-pc
identity=/root/.ssh/niri-builder
sudo ssh -i "$identity" "$remote" 'uname -m && nix --version'
pkg="path:$PWD#packages.x86_64-linux.niri-macbook"
sudo nix build --no-update-lock-file -L --max-jobs 0 \
  --builders "ssh-ng://$remote x86_64-linux $identity 1 1" \
  --option builders-use-substitutes true \
  --out-link "$HOME/result-niri-macbook" "$pkg^*"
```

Для WSL2 проще первый способ, входящий SSH и перенаправление портов не нужны.
