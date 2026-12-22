# pacgrab-enhanced: refresh pacgrab-managed packages before `yay -Syu` / `paru -Syu`,
# so the real pacman sync picks up the new [pacgrab] packages in the same upgrade.
# Installed by: sudo pacgrab install-hooks (removed by: sudo pacgrab uninstall-hooks)

function __pacgrab_issyu --description 'true if args request pacman sync + sysupgrade'
    set -l sync 0
    set -l upg 0
    for a in $argv
        switch $a
            case --
                break
            case --sync
                set sync 1
            case --sysupgrade
                set upg 1
            case '-*'
                if not string match -q -- '--*' $a
                    set -l flags (string sub -s 2 -- $a)
                    if string match -q -- '*S*' $flags
                        set sync 1
                    end
                    if string match -q -- '*u*' $flags
                        set upg 1
                    end
                end
        end
    end
    test $sync -eq 1 -a $upg -eq 1
end

function __pacgrab_pre_sync --description 'run pacgrab pre-sync (build-only repo refresh)'
    set -l code $PACGRAB_CODE
    if test -z "$code"
        set code '@PACGRAB_CODE@'
    end
    # '@*' (unrendered template) or a moved checkout -> XDG default. Never
    # compare against '@PACGRAB_CODE@': install-hooks substitutes it here,
    # making the check always true and silently skipping pre-sync.
    if string match -q -- '@*' "$code"; or not test -x "$code/pacgrab"
        set code $HOME/.local/share/pacgrab-code
    end
    set -l base $PACGRAB_BASE
    if test -z "$base"
        set base $AUR_LOCAL
    end
    if test -z "$base"
        set base '@PACGRAB_BASE@'
    end
    if string match -q -- '@*' "$base"
        set base $HOME/.local/share/pacgrab
    end
    if test -x "$code/pacgrab"
        env PACGRAB_BASE="$base" "$code/pacgrab" pre-sync
    end
end

if command -sq yay
    function yay --wraps yay --description 'yay with pacgrab pre-sync on -Syu'
        if __pacgrab_issyu $argv
            __pacgrab_pre_sync
        end
        command yay $argv
    end
end

if command -sq paru
    function paru --wraps paru --description 'paru with pacgrab pre-sync on -Syu'
        if __pacgrab_issyu $argv
            __pacgrab_pre_sync
        end
        command paru $argv
    end
end
