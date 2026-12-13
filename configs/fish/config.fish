set -gx EDITOR nano

if status is-interactive
    set -g fish_greeting ""
    if type -q starship
        starship init fish | source
    end
    if type -q fastfetch
        fastfetch
    end

    function fish_user_key_bindings
        bind \cl 'clear; commandline -f repaint'
    end
end
