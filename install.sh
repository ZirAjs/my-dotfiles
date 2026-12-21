#!/usr/bin/env bash

set -euo pipefail

repo_dir="$(unset CDPATH; cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
config_dir="$HOME/.config"
default_action="prompt"
action_flag_seen=false
dry_run=false
gui_mode="auto"
tpm_mode="prompt"
niri_mode="prompt"
niri_desktop_mode="prompt"

usage() {
    echo "Usage: $0 [--dry-run] [--overwrite|--backup|--skip] [--gui|--no-gui] [--tpm|--no-tpm] [--niri|--no-niri] [--niri-desktop|--no-niri-desktop]"
    echo "Link configuration files and optionally install TPM; install applications separately."
    echo "  --gui / --no-gui  Include / skip GUI tool configs and portals."
    echo "  --tpm / --no-tpm  Install / skip the tmux plugin manager."
    echo "  --niri / --no-niri  Add / skip the shared keyboard include in an existing Niri config."
    echo "  --niri-desktop / --no-niri-desktop  Add / skip the app-specific Niri include."
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run)  dry_run=true ;;
        --tpm|--no-tpm)
            if [[ "$tpm_mode" != "prompt" ]]; then
                echo "ERROR: choose only one of --tpm or --no-tpm" >&2
                exit 2
            fi
            tpm_mode="${1#--}"
            ;;
        --niri|--no-niri)
            if [[ "$niri_mode" != "prompt" ]]; then
                echo "ERROR: choose only one of --niri or --no-niri" >&2
                exit 2
            fi
            niri_mode="${1#--}"
            ;;
        --niri-desktop|--no-niri-desktop)
            if [[ "$niri_desktop_mode" != "prompt" ]]; then
                echo "ERROR: choose only one of --niri-desktop or --no-niri-desktop" >&2
                exit 2
            fi
            niri_desktop_mode="${1#--}"
            ;;
        --gui|--no-gui)
            if [[ "$gui_mode" != "auto" ]]; then
                echo "ERROR: choose only one of --gui or --no-gui" >&2
                exit 2
            fi
            gui_mode="${1#--}"
            ;;
        --overwrite|--backup|--skip)
            if [[ "$action_flag_seen" == true ]]; then
                echo "ERROR: choose only one of --overwrite, --backup, or --skip" >&2
                usage >&2
                exit 2
            fi
            action_flag_seen=true
            default_action="${1#--}"
            ;;
        -h|--help)   usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
    shift
done

packages=(
    btop
    nvim
    tmux
    yazi
    zsh
)

if [[ "$gui_mode" == "auto" ]]; then
    gui_mode="no-gui"
    gui_prompt='y/N'
    if [[ -n "${DISPLAY:-}" || -n "${WAYLAND_DISPLAY:-}" ]]; then
        gui_mode="gui"
        gui_prompt='Y/n'
        echo "Graphical session detected."
    else
        echo "No graphical session detected; defaulting to terminal configs only."
    fi

    if [[ -t 0 && "$dry_run" != true ]]; then
        while true; do
            printf 'Link GUI configs (Alacritty, Kitty, Zathura, portals)? [%s] ' "$gui_prompt"
            if ! read -r gui_answer; then
                break
            fi
            case "$gui_answer" in
                y|Y|yes|YES) gui_mode="gui"; break ;;
                n|N|no|NO) gui_mode="no-gui"; break ;;
                '') break ;;
                *) echo "Enter y or n." ;;
            esac
        done
    fi
fi

if [[ "$gui_mode" == "gui" ]]; then
    packages+=(alacritty kitty zathura xdg-desktop-portal xdg-desktop-portal-termfilechooser)
    echo "GUI configs: included"
else
    echo "GUI configs: skipped"
fi

show_depth_one() {
    local path="$1"
    local entries=()
    local index name marker

    printf '%s\n' "$path"
    if [[ ! -d "$path" || -L "$path" ]]; then
        return
    fi

    shopt -s nullglob dotglob
    entries=("$path"/*)
    shopt -u nullglob dotglob

    for ((index = 0; index < ${#entries[@]}; index++)); do
        name="${entries[$index]##*/}"
        marker='├──'
        if ((index == ${#entries[@]} - 1)); then
            marker='└──'
        fi
        if [[ -d "${entries[$index]}" && ! -L "${entries[$index]}" ]]; then
            name="$name/"
        fi
        printf '  %s %s\n' "$marker" "$name"
    done
}

choose_action() {
    local target_path="$1"
    local choice

    echo
    echo "WARN: the path already contains a config"
    show_depth_one "$target_path"
    echo
    echo "Choose an option:"
    echo "  1. overwrite (remove original)"
    echo "  2. backup and overwrite"
    echo "  3. skip"

    while true; do
        printf '> '
        if ! read -r choice; then
            echo
            echo "No input; skipping $target_path" >&2
            selected_action="skip"
            return
        fi
        case "$choice" in
            1) selected_action="overwrite"; return ;;
            2) selected_action="backup"; return ;;
            3) selected_action="skip"; return ;;
            *) echo "Enter 1, 2, or 3." >&2 ;;
        esac
    done
}

choose_file_action() {
    local target_path="$1"
    local choice

    echo
    echo "WARN: the path already exists"
    show_depth_one "$target_path"
    echo
    echo "Choose an option:"
    echo "  1. overwrite (remove original)"
    echo "  2. backup and overwrite"
    echo "  3. skip"

    while true; do
        printf '> '
        if ! read -r choice; then
            echo
            echo "No input; skipping $target_path" >&2
            selected_action="skip"
            return
        fi
        case "$choice" in
            1) selected_action="overwrite"; return ;;
            2) selected_action="backup"; return ;;
            3) selected_action="skip"; return ;;
            *) echo "Enter 1, 2, or 3." >&2 ;;
        esac
    done
}

make_staged_link() {
    local source_path="$1"
    local staged_link="$2"

    rm -f -- "$staged_link"
    ln -s -- "$source_path" "$staged_link"
    [[ -L "$staged_link" && -e "$staged_link" ]]
}

transaction_active=false
transaction_source=""
transaction_target=""
transaction_staged=""
transaction_original=""

begin_transaction() {
    transaction_source="$1"
    transaction_target="$2"
    transaction_staged="$3"
    transaction_original="${4:-}"
    transaction_active=true
}

finish_transaction() {
    transaction_active=false
    transaction_source=""
    transaction_target=""
    transaction_staged=""
    transaction_original=""
}

rollback_active_transaction() {
    local target_is_ours=false

    [[ "$transaction_active" == true ]] || return

    if [[ -L "$transaction_target" ]] &&
       [[ "$(readlink -f -- "$transaction_target")" == "$(readlink -f -- "$transaction_source")" ]]; then
        target_is_ours=true
        rm -f -- "$transaction_target"
    fi

    rm -f -- "$transaction_staged"

    if [[ -n "$transaction_original" ]] &&
       [[ -e "$transaction_original" || -L "$transaction_original" ]]; then
        if [[ ! -e "$transaction_target" && ! -L "$transaction_target" ]]; then
            mv -- "$transaction_original" "$transaction_target"
            echo "Restored after interruption: $transaction_target" >&2
        else
            echo "WARN: could not restore $transaction_target automatically" >&2
            echo "Original remains at: $transaction_original" >&2
        fi
    elif [[ "$target_is_ours" == true ]]; then
        echo "Removed incomplete link after interruption: $transaction_target" >&2
    fi

    finish_transaction
}

handle_signal() {
    local exit_code="$1"
    local signal_name="$2"

    trap - HUP INT TERM
    set +e
    echo >&2
    echo "Interrupted by $signal_name; rolling back the active target." >&2
    rollback_active_transaction
    exit "$exit_code"
}

trap 'handle_signal 129 HUP' HUP
trap 'handle_signal 130 INT' INT
trap 'handle_signal 143 TERM' TERM

install_new_link() {
    local source_path="$1"
    local target_path="$2"
    local staged_link="$3"

    begin_transaction "$source_path" "$target_path" "$staged_link"
    make_staged_link "$source_path" "$staged_link"
    mv -- "$staged_link" "$target_path"
    finish_transaction
}

install_bookokrat() {
    local source_dir="$repo_dir/bookokrat"
    local target_dir="${XDG_CONFIG_HOME:-$config_dir}/bookokrat"
    local source="$source_dir/keybindings.toml" target="$target_dir/keybindings.toml"
    local seed="$source_dir/defaults.yaml" settings="$target_dir/config.yaml"
    local staged action selected_action migration

    if [[ -L "$target_dir" ]] &&
       [[ "$(readlink -f -- "$target_dir")" == "$source_dir" ]]; then
        if [[ "$dry_run" == true ]]; then
            echo "WOULD MIGRATE: $target_dir to local settings and linked keybindings"
            return
        fi
        (
            migration="$(mktemp -d -- "${target_dir%/*}/.my-dotfiles-bookokrat.XXXXXX")"
            trap '
                if [[ -L "$migration/original" && ! -e "$target_dir" && ! -L "$target_dir" ]]; then
                    mv -T -- "$migration/original" "$target_dir"
                fi
                rm -rf -- "$migration"
            ' EXIT
            trap 'exit 1' HUP INT TERM
            mkdir -- "$migration/config"
            if [[ -f "$settings" ]]; then
                cp -p -- "$settings" "$migration/config/config.yaml"
            else
                install -m 600 -- "$seed" "$migration/config/config.yaml"
            fi
            if [[ -f "$settings.bak" ]]; then
                cp -p -- "$settings.bak" "$migration/config/config.yaml.bak"
            fi
            ln -s -- "$source" "$migration/config/keybindings.toml"
            mv -T -- "$target_dir" "$migration/original"
            mv -T -- "$migration/config" "$target_dir"
        )
        echo "Migrated: $target_dir to local settings and linked keybindings"
        return
    fi

    if [[ -L "$target_dir" || ( -e "$target_dir" && ! -d "$target_dir" ) ]]; then
        echo "WARN: expected a local Bookokrat directory; skipping $target_dir" >&2
        return
    fi
    if [[ "$dry_run" != true ]]; then
        mkdir -p -- "$target_dir"
    fi
    if [[ ! -e "$settings" && ! -L "$settings" ]]; then
        if [[ "$dry_run" == true ]]; then
            echo "WOULD CREATE: $settings from $seed"
        else
            # A running Bookokrat may create its config before the installer does.
            (umask 077; set -o noclobber; cat -- "$seed" > "$settings")
            echo "Created local Bookokrat settings: $settings"
        fi
    fi
    if [[ -L "$target" && "$(readlink -f -- "$target")" == "$source" ]]; then
        echo "OK: already linked $target"
        return
    fi
    if [[ ! -e "$target" && ! -L "$target" ]]; then
        if [[ "$dry_run" == true ]]; then
            echo "WOULD LINK: $target -> $source"
        else
            ln -s -- "$source" "$target"
            echo "Linked: $target -> $source"
        fi
        return
    fi

    action="$default_action"
    if [[ "$action" == "prompt" ]]; then
        choose_file_action "$target"
        action="$selected_action"
    fi
    if [[ "$action" == "skip" ]]; then
        echo "Skipped: $target"
        return
    fi
    if [[ "$dry_run" == true ]]; then
        echo "WOULD REPLACE ($action): $target -> $source"
        return
    fi
    if [[ "$action" == "backup" ]]; then
        if [[ -z "$backup_dir" ]]; then
            backup_dir="${XDG_STATE_HOME:-$HOME/.local/state}/my-dotfiles/backups/$(date +%Y%m%d-%H%M%S)-$$"
        fi
        mkdir -p -- "$backup_dir"
        cp -a -- "$target" "$backup_dir/bookokrat-keybindings.toml"
    fi
    staged="$target_dir/.my-dotfiles-keybindings-$$"
    make_staged_link "$source" "$staged"
    if ! mv -Tf -- "$staged" "$target"; then
        rm -f -- "$staged"
        return 1
    fi
    echo "Linked: $target -> $source"
}

echo "Repository: $repo_dir"
echo "Target:     $config_dir"
echo "Mode:       $default_action"
if [[ "$dry_run" == true ]]; then
    echo "DRY RUN: no files will be changed"
fi

if [[ "$dry_run" != true ]]; then
    mkdir -p -- "$config_dir"
fi

zsh_local_example="$repo_dir/zsh/local.zsh.example"
zsh_local="$repo_dir/zsh/local.zsh"
if [[ -f "$zsh_local_example" && ! -e "$zsh_local" ]]; then
    if [[ "$dry_run" == true ]]; then
        echo "WOULD CREATE: $zsh_local from its tracked example"
    else
        cp -- "$zsh_local_example" "$zsh_local"
        echo "Created machine-local Zsh config: $zsh_local"
    fi
fi

backup_dir=""
install_bookokrat

if [[ "$gui_mode" == "gui" && -d "$repo_dir/alacritty/themes" ]]; then
    alacritty_local_theme="$repo_dir/alacritty/themes/noctalia.toml"
    if [[ ! -e "$alacritty_local_theme" && ! -L "$alacritty_local_theme" ]]; then
        if [[ "$dry_run" == true ]]; then
            echo "WOULD CREATE: empty $alacritty_local_theme (use fallback theme)"
        else
            touch -- "$alacritty_local_theme"
            echo "Created empty local Alacritty theme; fallback theme remains active."
        fi
    fi
fi

for package in "${packages[@]}"; do
    source_path="$repo_dir/$package"
    target_path="$config_dir/$package"
    staged_link="$config_dir/.my-dotfiles-link-$package-$$"
    displaced_path="$config_dir/.my-dotfiles-old-$package-$$"

    if [[ ! -d "$source_path" ]]; then
        echo "WARN: missing source; skipping $source_path" >&2
        continue
    fi

    if [[ -L "$target_path" ]] &&
       [[ "$(readlink -f -- "$target_path")" == "$(readlink -f -- "$source_path")" ]]; then
        echo "OK: already linked $target_path"
        continue
    fi

    if [[ ! -e "$target_path" && ! -L "$target_path" ]]; then
        if [[ "$dry_run" == true ]]; then
            echo "WOULD LINK: $target_path -> $source_path"
        else
            install_new_link "$source_path" "$target_path" "$staged_link"
            echo "Linked: $target_path -> $source_path"
        fi
        continue
    fi

    action="$default_action"
    if [[ "$action" == "prompt" ]]; then
        selected_action=""
        choose_action "$target_path"
        action="$selected_action"
    fi

    case "$action" in
        overwrite)
            if [[ "$dry_run" == true ]]; then
                echo "WOULD REPLACE: $target_path"
                continue
            fi

            begin_transaction "$source_path" "$target_path" "$staged_link" "$displaced_path"
            make_staged_link "$source_path" "$staged_link"
            rm -rf -- "$displaced_path"
            mv -- "$target_path" "$displaced_path"
            if mv -- "$staged_link" "$target_path"; then
                finish_transaction
                rm -rf -- "$displaced_path"
                echo "Replaced: $target_path"
            else
                mv -- "$displaced_path" "$target_path"
                rm -f -- "$staged_link"
                finish_transaction
                echo "ERROR: replacement failed; original restored: $target_path" >&2
                exit 1
            fi
            ;;
        backup)
            if [[ "$dry_run" == true ]]; then
                echo "WOULD BACK UP AND REPLACE: $target_path"
                continue
            fi

            if [[ -z "$backup_dir" ]]; then
                backup_dir="${XDG_STATE_HOME:-$HOME/.local/state}/my-dotfiles/backups/$(date +%Y%m%d-%H%M%S)-$$"
                mkdir -p -- "$backup_dir"
            fi

            begin_transaction "$source_path" "$target_path" "$staged_link" "$backup_dir/$package"
            make_staged_link "$source_path" "$staged_link"
            mv -- "$target_path" "$backup_dir/$package"
            if mv -- "$staged_link" "$target_path"; then
                finish_transaction
                echo "Backed up and linked: $target_path"
            else
                mv -- "$backup_dir/$package" "$target_path"
                rm -f -- "$staged_link"
                finish_transaction
                echo "ERROR: replacement failed; backup restored: $target_path" >&2
                exit 1
            fi
            ;;
        skip)
            echo "Skipped: $target_path"
            ;;
    esac
done

zshrc_source="$repo_dir/zsh/zshrc"
zshrc_target="$HOME/.zshrc"
staged_link="$HOME/.my-dotfiles-link-zshrc-$$"
displaced_path="$HOME/.my-dotfiles-old-zshrc-$$"

if [[ ! -f "$zshrc_source" ]]; then
    echo "WARN: missing source; skipping $zshrc_source" >&2
elif [[ -L "$zshrc_target" ]] &&
     [[ "$(readlink -f -- "$zshrc_target")" == "$(readlink -f -- "$zshrc_source")" ]]; then
    echo "OK: already linked $zshrc_target"
elif [[ ! -e "$zshrc_target" && ! -L "$zshrc_target" ]]; then
    if [[ "$dry_run" == true ]]; then
        echo "WOULD LINK: $zshrc_target -> $zshrc_source"
    else
        install_new_link "$zshrc_source" "$zshrc_target" "$staged_link"
        echo "Linked: $zshrc_target -> $zshrc_source"
    fi
else
    action="$default_action"
    if [[ "$action" == "prompt" ]]; then
        selected_action=""
        choose_file_action "$zshrc_target"
        action="$selected_action"
    fi

    case "$action" in
        overwrite)
            if [[ "$dry_run" == true ]]; then
                echo "WOULD REPLACE: $zshrc_target"
            else
                begin_transaction "$zshrc_source" "$zshrc_target" "$staged_link" "$displaced_path"
                make_staged_link "$zshrc_source" "$staged_link"
                rm -rf -- "$displaced_path"
                mv -- "$zshrc_target" "$displaced_path"
                if mv -- "$staged_link" "$zshrc_target"; then
                    finish_transaction
                    rm -rf -- "$displaced_path"
                    echo "Replaced: $zshrc_target"
                else
                    mv -- "$displaced_path" "$zshrc_target"
                    rm -f -- "$staged_link"
                    finish_transaction
                    echo "ERROR: replacement failed; original restored: $zshrc_target" >&2
                    exit 1
                fi
            fi
            ;;
        backup)
            if [[ "$dry_run" == true ]]; then
                echo "WOULD BACK UP AND REPLACE: $zshrc_target"
            else
                if [[ -z "$backup_dir" ]]; then
                    backup_dir="${XDG_STATE_HOME:-$HOME/.local/state}/my-dotfiles/backups/$(date +%Y%m%d-%H%M%S)-$$"
                    mkdir -p -- "$backup_dir"
                fi
                begin_transaction "$zshrc_source" "$zshrc_target" "$staged_link" "$backup_dir/zshrc"
                make_staged_link "$zshrc_source" "$staged_link"
                mv -- "$zshrc_target" "$backup_dir/zshrc"
                if mv -- "$staged_link" "$zshrc_target"; then
                    finish_transaction
                    echo "Backed up and linked: $zshrc_target"
                else
                    mv -- "$backup_dir/zshrc" "$zshrc_target"
                    rm -f -- "$staged_link"
                    finish_transaction
                    echo "ERROR: replacement failed; backup restored: $zshrc_target" >&2
                    exit 1
                fi
            fi
            ;;
        skip)
            echo "Skipped: $zshrc_target"
            ;;
    esac
fi

add_niri_include() {
    local label="$1" source_path="$2" mode="$3"
    local target_path="$config_dir/niri/config.kdl"
    local include_line="include \"$source_path\""
    local home_include="" line found=false staged_path answer

    [[ "$mode" != no-* ]] || return 0
    if [[ ! -f "$source_path" ]]; then
        echo "WARN: missing Niri $label module; skipping $source_path" >&2
        return
    fi
    if [[ ! -f "$target_path" ]]; then
        echo "Niri $label include skipped: no existing config at $target_path"
        return
    fi

    if [[ "$source_path" == "$HOME/"* ]]; then
        home_include="include \"~/${source_path#"$HOME/"}\""
    fi
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line#"${line%%[![:space:]]*}"}"
        if [[ "$line" == "$include_line" ||
              ( -n "$home_include" && "$line" == "$home_include" ) ]]; then
            found=true
            break
        fi
    done < "$target_path"
    if [[ "$found" == true ]]; then
        echo "OK: Niri $label module already included in $target_path"
        return
    fi
    if [[ "$label" == desktop ]] &&
       grep -Eq '^[[:space:]]*(spawn-at-startup "(fcitx5|noctalia)"|prefer-no-csd([[:space:]]|$)|match app-id="(kitty|org\.kde\.kate|dev\.noctalia\.Noctalia)"|Mod\+T hotkey-overlay-title="Open Terminal: Kitty")' "$target_path"; then
        echo "WARN: inline desktop settings found in $target_path; move them before adding the desktop include." >&2
        return
    fi
    if [[ -L "$target_path" ]]; then
        echo "WARN: Niri config is a symlink; add the include in its source file: $target_path" >&2
        return
    fi

    if [[ "$mode" == prompt ]]; then
        mode="skip"
        if [[ "$dry_run" == true ]]; then
            echo "WOULD ASK: Add Niri $label include? (y/n)"
        elif [[ -t 0 ]]; then
            while true; do
                printf 'Add Niri %s include to %s? [y/N] ' "$label" "$target_path"
                if ! read -r answer; then
                    break
                fi
                case "$answer" in
                    y|Y|yes|YES) mode="add"; break ;;
                    n|N|no|NO|'') break ;;
                    *) echo "Enter y or n." ;;
                esac
            done
        fi
    else
        mode="add"
    fi
    [[ "$mode" == add ]] || return 0

    if [[ "$dry_run" == true ]]; then
        echo "WOULD ADD: $include_line to $target_path (with backup)"
        return
    fi

    staged_path="$config_dir/niri/.my-dotfiles-config-$$"
    cp -p -- "$target_path" "$staged_path"
    printf '\n%s\n' "$include_line" >> "$staged_path"
    if command -v niri >/dev/null 2>&1 && ! niri validate -c "$staged_path"; then
        rm -f -- "$staged_path"
        echo "ERROR: Niri config validation failed; original left untouched." >&2
        exit 1
    fi
    if [[ -z "$backup_dir" ]]; then
        backup_dir="${XDG_STATE_HOME:-$HOME/.local/state}/my-dotfiles/backups/$(date +%Y%m%d-%H%M%S)-$$"
        mkdir -p -- "$backup_dir"
    fi
    if [[ ! -e "$backup_dir/niri-config.kdl" ]] &&
       ! cp -p -- "$target_path" "$backup_dir/niri-config.kdl"; then
        rm -f -- "$staged_path"
        exit 1
    fi
    mv -- "$staged_path" "$target_path"
    echo "Added Niri $label include: $target_path"
}

add_niri_include keyboard "$repo_dir/niri/keyboard.kdl" "$niri_mode"
add_niri_include desktop "$repo_dir/niri/desktop.kdl" "$niri_desktop_mode"

if [[ -n "$backup_dir" ]]; then
    echo
    echo "Backups saved in: $backup_dir"
fi

# Install only into the repository configuration, after its link is in place.
tpm_path="$repo_dir/tmux/plugins/tpm"
if [[ -e "$tpm_path" || -L "$tpm_path" ]]; then
    echo "TPM path already exists; skipping installation: $tpm_path"
elif [[ "$dry_run" == true ]]; then
    if [[ "$tpm_mode" == "tpm" ]]; then
        echo "WOULD INSTALL TPM after linking tmux: $tpm_path"
    elif [[ "$tpm_mode" == "prompt" ]]; then
        echo "WOULD ASK: Install TPM as well? (y/n)"
    fi
elif [[ -L "$config_dir/tmux" ]] &&
     [[ "$(readlink -f -- "$config_dir/tmux")" == "$(readlink -f -- "$repo_dir/tmux")" ]]; then
    if [[ "$tpm_mode" == "prompt" ]]; then
        tpm_mode="no-tpm"
        if [[ -t 0 ]]; then
            while true; do
                printf 'Install TPM as well? (y/n) '
                if ! read -r tpm_answer; then
                    break
                fi
                case "$tpm_answer" in
                    y|Y|yes|YES) tpm_mode="tpm"; break ;;
                    n|N|no|NO|'') break ;;
                    *) echo "Enter y or n." ;;
                esac
            done
        fi
    fi
    if [[ "$tpm_mode" == "tpm" ]]; then
        if ! command -v git >/dev/null 2>&1; then
            echo "ERROR: Git is required to install TPM. Config links are already installed." >&2
            exit 1
        fi
        mkdir -p -- "$repo_dir/tmux/plugins"
        git clone https://github.com/tmux-plugins/tpm.git "$tpm_path"
        echo "TPM installed. In tmux, press prefix then I to install plugins."
    fi
elif [[ "$tpm_mode" == "tpm" ]]; then
    echo "TPM installation skipped: tmux is not linked to this repository."
fi
