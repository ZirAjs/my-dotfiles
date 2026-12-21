# my-dotfiles

Configuration for Alacritty, Bookokrat, btop, Kitty, Neovim, Niri, tmux,
Yazi, Zathura, Zsh, and the terminal file chooser portal.

Niri, systemd, and Noctalia configuration directories are intentionally not
linked. The installer can add shared keyboard and desktop includes to an
existing local Niri config.

Niri 25.11 or newer can load a tracked keyboard module while keeping
machine-specific output settings in its local config. The tracked
`niri/keyboard.kdl` maps Caps Lock to an additional Ctrl key with
`ctrl:nocaps` and keeps `korean:ralt_hangul` for the right Alt Hangul key.
Interactive `./install.sh` asks `Add Niri keyboard include ...? [y/N]` when an
existing Niri config needs it. Use `--niri` or `--no-niri` for unattended runs;
the default is to skip it without a terminal. The installer appends an absolute
path, checks the result with `niri validate` when Niri is installed, and saves
a copy of the original in the normal backup directory. It never replaces the
Niri config directory and skips symlinked Niri config files.

To add the include manually, put this at the top level of the active
`~/.config/niri/config.kdl`, after the existing `input` block. Adjust the path
if the repository is elsewhere:

```kdl
include "~/my-dotfiles/niri/keyboard.kdl"
```

The `~` path form requires Niri 26.04 or newer. For Niri 25.11 through
26.03, use the absolute repository path. Niri reloads included files when
they change. Keep monitor `output` blocks only in the local config; Niri does
not merge two definitions of the same output.

`niri/desktop.kdl` contains the portable, app-dependent Niri changes:
Fcitx 5 and Noctalia startup, window rules, `prefer-no-csd`, and custom binds.
The installer asks separately whether to include it when it is missing; use
`--niri-desktop` or `--no-niri-desktop` for unattended runs. Include it only on
machines with those applications. When migrating an existing config, first
remove equivalent inline startup commands and window rules so they do not run
twice. The installer skips the desktop include when it finds these inline
settings. To include it manually:

```kdl
include "~/my-dotfiles/niri/desktop.kdl"
```

Keep monitor `output` blocks, the disabled default Waybar startup, and the
removed default Fuzzel bind in the local config. Install and configure
`fcitx5-hangul` separately for Korean input; the Caps Lock mapping belongs to
Niri, not to the input method.

PDF default applications are stored in `~/.config/mimeapps.list`. Set Zathura
once on a new machine, if desired, with:

```sh
xdg-mime default org.pwmt.zathura.desktop application/pdf
```

## Link configs

`install.sh` links configuration files and can install TPM from
`https://github.com/tmux-plugins/tpm.git`. Install applications, fonts, and
tmux plugins separately. It does not install packages or change your login shell.

Preview the changes first:

    ./install.sh --dry-run --backup

Run interactively:

    ./install.sh

After linking tmux, interactive setup asks `Install TPM as well? (y/n)` if
the TPM directory is absent. Use `--tpm` or `--no-tpm` to choose explicitly.
Noninteractive runs skip TPM unless `--tpm` is supplied. Dry runs never clone.
After installation, press the tmux prefix followed by `I` to install plugins.

Interactive setup asks whether to link GUI tool configurations
(Alacritty, Kitty, Zathura, and portals). A `DISPLAY` or `WAYLAND_DISPLAY` environment
variable defaults the answer to yes; otherwise it defaults to no for server
sessions. This detects the current session, so a desktop accessed through SSH
may default to no. You can always choose either answer.

For unattended installs and dry runs, the detected default is used without
prompting. Override detection explicitly:

    ./install.sh --no-gui --backup
    ./install.sh --gui --dry-run --backup

This installer links configurations; it does not install application binaries.
Skipping GUI configurations leaves any existing GUI configs in place.
When GUI configs are included, the installer creates an empty, Git-ignored
`alacritty/themes/noctalia.toml` if absent. This keeps the fallback theme active
without a missing-import warning; Noctalia can populate the file later.

### Bookokrat

The installer links the shared `bookokrat/keybindings.toml` into a local
Bookokrat config directory and uses `bookokrat/defaults.yaml` to initialize
`config.yaml` once. It migrates the old directory symlink and preserves its
existing settings. Bookokrat saves the current zoom, pan, and render mode
in the local `config.yaml` under `${XDG_CONFIG_HOME:-$HOME/.config}/bookokrat`.

The PDF keys follow Zathura for common reading actions. Use `s` for fit width,
`a` for fit height, `Space` and `Shift+Space` or `Backspace` to scroll by a
screen, and `J` or `K` to change pages. In page mode, scrolling stops at the
current page's edges. On a terminal that supports continuous PDF scrolling,
press `Ctrl+W` then `Shift+S` to switch modes. Horizontal panning is visible
when the PDF is wider than the viewport.

### Terminal file chooser portal

GUI setup links `xdg-desktop-portal/niri-portals.conf` and
`xdg-desktop-portal-termfilechooser/config`. The Niri portal configuration
preserves the packaged `gnome;gtk` defaults and selects `termfilechooser` for
file dialogs, with `gtk` as a fallback when the backend is unavailable.
The file chooser configuration starts Yazi in Kitty. Install
`xdg-desktop-portal-termfilechooser`, `yazi`, and `kitty` separately; the
linker only installs configuration. The installed backend must provide
`termfilechooser.portal` and `yazi-wrapper.sh` in the portal data directories.
After linking, restart the user `xdg-desktop-portal` service or log out and
back in, then restart applications using file dialogs.

When a target already exists, the installer offers:

1. Replace it with a symlink to this repository.
2. Move it to a timestamped backup and replace it with a symlink.
3. Skip it.

The global flags --overwrite, --backup, and --skip apply one choice to every
conflict. Choose only one action flag; any one of them can be combined with
--dry-run.

Backup mode stores originals below, and Niri include edits always save a copy
there:

    ${XDG_STATE_HOME:-$HOME/.local/state}/my-dotfiles/backups/

To restore a backup, remove the corresponding symlink and move the saved item
back into its original location. Configuration directories belong under
`$HOME/.config`; the Zsh entry point belongs at `~/.zshrc`.

## Requirements

- Bash and standard Linux file utilities to run the linker
- The applications whose configurations you use
- JetBrainsMono Nerd Font for the Alacritty configuration and icon glyphs

See [nvim/README.md](nvim/README.md) for Neovim versions and dependencies.

## Manual user installation

The commands below are optional and run separately from `install.sh`. Skip
anything already installed. Run them on the machine where you will use the
tools, including SSH servers. Zsh, tmux, Git, curl, tar, gzip, and a C compiler
must be available separately; these commands do not install system packages.

For a Bash session, make user-installed commands available immediately:

```sh
export PATH="$HOME/.local/bin:$PATH"
```

### Neovim

Install the [official Neovim 0.12.6 archive](https://github.com/neovim/neovim/releases/tag/v0.12.6)
under `~/.local/opt` and expose its command under `~/.local/bin`:

```sh
curl -fLO https://github.com/neovim/neovim/releases/download/v0.12.6/nvim-linux-x86_64.tar.gz
mkdir -p ~/.local/opt ~/.local/bin
tar -C ~/.local/opt -xzf nvim-linux-x86_64.tar.gz
ln -sfn ~/.local/opt/nvim-linux-x86_64/bin/nvim ~/.local/bin/nvim
nvim --version
rm nvim-linux-x86_64.tar.gz
```

These commands target Linux x86_64. On Linux ARM64, replace
`nvim-linux-x86_64` with `nvim-linux-arm64` throughout.

After linking this repository's configs, start `nvim`. To install missing
plugins at the commits recorded in `lazy-lock.json`, run:

```vim
:lua require("lazy").install({ lockfile = true })
```

Restart Neovim afterwards. Use `:Lazy restore` to return installed plugins to
the commits in the lockfile. `:Lazy sync` includes updates, and a plain
`:Lazy install` can rewrite the lockfile; use the command above to reproduce
the recorded versions. Only run updates when you intend to review and commit
the resulting lockfile changes.

### Tree-sitter CLI

Install the [official Tree-sitter CLI](https://github.com/tree-sitter/tree-sitter/releases/latest)
under `~/.local/bin`:

```sh
curl -fLO https://github.com/tree-sitter/tree-sitter/releases/latest/download/tree-sitter-linux-x64.gz
gzip -d tree-sitter-linux-x64.gz
mkdir -p ~/.local/bin
install -m 755 tree-sitter-linux-x64 ~/.local/bin/tree-sitter
tree-sitter --version
rm tree-sitter-linux-x64
```

On Linux ARM64, replace `linux-x64` with `linux-arm64`. The Neovim config
requires Tree-sitter CLI 0.26.1 or newer and a C compiler for parser builds.

### TPM and tmux plugins

After linking the tmux configuration, clone
[TPM](https://github.com/tmux-plugins/tpm) into the path used by this config:

```sh
mkdir -p ~/.config/tmux/plugins
git clone https://github.com/tmux-plugins/tpm.git ~/.config/tmux/plugins/tpm
```

Skip cloning if TPM is already installed there. Because `~/.config/tmux` is a
symlink, TPM and downloaded plugins live in this repository's ignored
`tmux/plugins` directory.

Start tmux:

```sh
tmux
```

Inside tmux, load the configuration explicitly if the session was already
running, or if it still uses the default `Ctrl+b` prefix:

```sh
tmux source-file ~/.config/tmux/tmux.conf
tmux show-options -g prefix
```

The result should be `prefix C-Space`. Press **Ctrl+Space**, release it, then
press **Shift+i** to install the declared plugins. For intentional plugin
updates, use **Ctrl+Space**, then **Shift+u**.

## Zsh

The installer links both the configuration directory and the Zsh entry point:

    ~/.config/zsh -> my-dotfiles/zsh
    ~/.zshrc      -> my-dotfiles/zsh/zshrc

Machine-specific shell configuration belongs in zsh/local.zsh. That file is
ignored by Git; zsh/local.zsh.example is the tracked template.

Zsh searches `~/.local/bin` before system directories and other configured
tool directories. Duplicate PATH entries are removed. This priority is applied
again after startup environment activation and machine-local configuration.

Zsh loads autosuggestions and syntax highlighting from
`${XDG_DATA_HOME:-$HOME/.local/share}/zsh/plugins` first, then falls back to
system plugin directories. To install these plugins manually for your user:

```sh
zsh_plugins_dir="${XDG_DATA_HOME:-$HOME/.local/share}/zsh/plugins"
mkdir -p "$zsh_plugins_dir"
git clone https://github.com/zsh-users/zsh-autosuggestions.git "$zsh_plugins_dir/zsh-autosuggestions"
git clone https://github.com/zsh-users/zsh-syntax-highlighting.git "$zsh_plugins_dir/zsh-syntax-highlighting"
exec zsh
```

Run these commands on each machine where you use the configuration, including
SSH servers. The linker does not download plugins.

## Local-only files

These files are deliberately not distributed:

- alacritty/themes/noctalia.toml
- zsh/local.zsh
- logs, backup files, agent metadata, and downloaded tmux plugins

Keep secrets and machine-specific settings in ignored local files. Before the
first commit, review filenames and configuration contents for credentials and
absolute machine-specific paths.
