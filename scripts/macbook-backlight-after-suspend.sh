#!/usr/bin/env bash

device=:white:kbd_backlight
led=/sys/class/leds/$device

# Wait for the LED and any saved level restored by udev after re-enumeration.
for ((attempt = 0; attempt < 20 && SECONDS < 8; attempt++)); do
    if [[ -r $led/max_brightness && -w $led/brightness ]] &&
        IFS= read -r maximum < "$led/max_brightness" &&
        [[ $maximum =~ ^[1-9][0-9]{0,9}$ ]] &&
        udevadm wait --timeout=1 "$led" &&
        timeout 2s systemctl start "systemd-backlight@leds:$device.service"; then
        target=$(((maximum + 50) / 100))
        (( target > 0 )) || target=1
        if printf '%d\n' "$target" > "$led/brightness"; then
            sleep 0.25
            if IFS= read -r actual < "$led/brightness" && [[ $actual == "$target" ]]; then
                printf 'Keyboard backlight set after suspend: %d/%d (1%%).\n' "$actual" "$maximum"
                exit 0
            fi
        fi
    fi
    sleep 0.25
done

printf '%s\n' 'Keyboard backlight unavailable after suspend or failed to retain 1%.' >&2
exit 1
