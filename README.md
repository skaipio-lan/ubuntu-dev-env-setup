# Ubuntu workstation setup

Phase 1 configures a local Ubuntu 26.04 LTS installation with eight base packages: build-essential (C and C++ compilers and make), CA certificates, CMake, curl, Java (`default-jdk`, OpenJDK with its runtime), Git, htop, and unzip. Python 3 is installed by `setup.sh` together with ansible-core. The inventory names the Dell Pro Max 16 as the first workstation. GNOME, development toolchains, Docker, desktop applications, dotfiles, and discovery tooling are planned for later phases.

## First run

Start from an installed Ubuntu 26.04 system with Bash, sudo access, and working Ubuntu APT repositories including Universe. Clone this repository with Git (install Git first if needed), enter the checkout, and run as your usual login user:

```bash
./setup.sh
```

The script uses APT to install missing prerequisites (ansible-core, python3-apt, and sudo), processes requirements.yml with Ansible Galaxy, and runs the local playbook. The `community.general` collection is installed into `~/.ansible/collections`. Enter your sudo password at the become-password prompt. The play recap reports changes per host, and a failed run returns a nonzero exit status.

## Preview and repeat

```bash
./setup.sh --check --diff
./setup.sh --tags base
./setup.sh
```

To preview before your first apply, install the prerequisites with `sudo apt-get update && sudo apt-get install --no-install-recommends ansible-core python3-apt sudo`. Check mode reports missing prerequisites and exits before installing them. The APT module predicts package changes. An immediate repeat after a successful apply should report `changed=0`.

## Configure a profile

Edit `group_vars/all.yml` to set shared role switches. Each role has a flat switch named `install_<role>` (for example `install_base`). A switch that is missing or `false` skips its role. Because the switches are separate variables, a machine or a single run can override one without restating the others. Tags narrow the enabled roles for one run. To try an override without editing files:

```bash
./setup.sh -e install_base=false
```

The package list lives in `roles/base/defaults/main.yml`. To curate it for this laptop, create `host_vars/dell_pro_max_16.yml` with a complete replacement list:

```yaml
base_packages:
  - build-essential
  - ca-certificates
  - cmake
  - curl
  - default-jdk
  - git
  - htop
  - unzip
  - jq
```

Removing a package from this list leaves installed copies in place. Use Ubuntu archive package names. Keep credentials and private keys out of Git.

The base role also sets kernel parameters from `base_sysctl` in `/etc/sysctl.d/60-ubuntu-dev-env-setup.conf` and applies them immediately. By default it raises the inotify limits that editors, language servers, and file-watching build tools use up: `fs.inotify.max_user_watches` to 524288 and `fs.inotify.max_user_instances` to 1024 (Ubuntu's defaults are 65536 and 128). Check the values with `sysctl fs.inotify`. Removing an entry restores Ubuntu's default at the next boot.

The base role also sets up a swap file as large as the RAM (`base_swap`, tag `swap`). The size is the total memory rounded up to a whole GiB, unless `base_swap_size_mib` is set.

- The file is `/swapfile`, created with `mkswap --file`, added to `/etc/fstab`, and turned on immediately. If its size no longer matches, for example after a RAM upgrade, it is recreated.
- Ubuntu's installer creates a smaller `/swap.img`. Once `/swapfile` is active, files listed in `base_swap_replaced_files` are turned off, removed from `/etc/fstab`, and deleted. Turning a swap file off moves its contents into RAM or the new swap file, so the first run can take a few minutes when the old file is full.
- Resizing an active `/swapfile` means turning it off first. The run stops instead if its contents would not fit in available memory with `base_swap_min_free_mib` to spare; close some applications or reboot, then rerun. It also stops if the file would leave less than `base_swap_min_free_disk_mib` free on disk.
- Hibernation is not configured.

Supported Ubuntu releases are listed once in `supported_ubuntu_versions` in `group_vars/all.yml`; the playbook stops on any other release.

For another machine, use a separate inventory with its own host alias in the workstations group and run the checkout locally there. A local connection always refers to the machine executing Ansible. Keep hardware-specific variables under the matching host alias. Add future roles to playbook.yml with their own tag and an `install_<role>` switch, guarded with `when: install_<role> | default(false) | bool`. Put user settings in user-scoped tasks and elevate only tasks that need system privileges.

## Shell

The `shell` role (`install_shell`, tag `shell`) installs zsh, clones Oh My Zsh into `~/.oh-my-zsh`, writes `~/.zshrc` and `~/.zprofile`, and makes zsh your login shell. Log out and back in for the login-shell change to apply.

- Change the theme or plugins with `shell_ohmyzsh_theme` and `shell_ohmyzsh_plugins` (see `roles/shell/defaults/main.yml`), in `group_vars/all.yml` or `host_vars/<host>.yml`.
- `~/.zshrc` is managed by Ansible. Editing it directly is undone on the next run, and Ansible keeps a timestamped backup of the replaced version. Put machine-specific settings and secrets in `~/.zshrc.local`, which `~/.zshrc` sources and Git never sees.
- `~/.zprofile` loads `~/.profile`, so zsh keeps the PATH entries Ubuntu sets there, such as `~/.local/bin`.
- Oh My Zsh is cloned once and not updated by Ansible. It reminds you when updates are available; run `omz update` to apply them.
- Set `shell_set_default: false` to install everything without changing your login shell.

## Git

The `git` role (`install_git`, tag `git`) installs Git and [Git LFS](https://git-lfs.com) from the Ubuntu archive (`git_packages` in `roles/git/defaults/main.yml`) and manages global settings in `~/.gitconfig`.

- Installing the `git-lfs` package runs `git lfs install --system`, so the LFS filters are enabled for every user in `/etc/gitconfig`; nobody needs to run `git lfs install`. Repositories cloned before Git LFS was installed need `git lfs pull` to download their LFS files.
- Shared settings live in `git_global_config` (`roles/git/defaults/main.yml`); it sets `init.defaultBranch` to `main`. Removing an entry stops managing it but does not unset it.
- Your name and email come from `user.yml` at the repository root, which Git ignores:

  ```bash
  cp user.example.yml user.yml   # then uncomment and edit the values
  ./setup.sh --tags git
  ```

  Without `user.yml`, the role leaves `user.name` and `user.email` unchanged and prints a reminder. `user.yml` is loaded as play variables, so it takes precedence over `group_vars` and `host_vars`. Never put passwords, tokens, or keys in it.

## Development tools

The `development` role (`install_development`, tag `development`) installs development packages from the Ubuntu archive, listed in `development_packages` (`roles/development/defaults/main.yml`). It currently installs `ansible-lint`, which also brings `yamllint`.

Lint this repository from its root before committing:

```bash
ansible-lint
```

The rules and profile are configured in `.ansible-lint`.

### Neovim

The `development` role installs [Neovim](https://neovim.io) (`nvim`) from the Ubuntu archive (universe) when `development_neovim` is true (tag `nvim`). The package goes into `/usr/bin`, so every user on the machine can use it, and APT updates it with the rest of the system. Extra packages, such as `python3-pynvim`, can be added to `development_neovim_packages`.

- **Defaults for all users:** `/etc/xdg/nvim/sysinit.vim` is written from `development_neovim_sysinit`. By default it makes indentation 4 spaces (`expandtab`, `tabstop`, `softtabstop`, and `shiftwidth` all set to 4). Neovim reads this file before each user's `~/.config/nvim/init.lua` or `init.vim`, so users can override any of it. Filetype plugins may still change indentation for some languages; Makefiles, for example, keep real tabs. The role owns the file and overwrites manual edits.
- **Default editor:** with `development_neovim_default_editor: true`, `nvim` is selected for the `editor` and `vi` alternatives (listed in `development_neovim_alternatives`; add `vim` to redirect that command too), and `EDITOR=nvim` and `VISUAL=nvim` are set in `/etc/environment`. The variables apply from the next login. A user can still choose another editor by setting `EDITOR` and `VISUAL` in their own shell startup files. Run `sudo update-alternatives --config editor` to pick another system default.

### Python (pyenv) and Node.js (nvm)

The `development` role also installs [pyenv](https://github.com/pyenv/pyenv) and [nvm](https://github.com/nvm-sh/nvm) as Git checkouts of pinned release tags, in `~/.pyenv` and `~/.nvm`. Each has its own switch and tag:

| Tool | Switch | Tag | Tool version | Language version |
| --- | --- | --- | --- | --- |
| pyenv | `development_python` | `python` | `development_pyenv_version` | `development_python_version` (`3.15`) |
| nvm | `development_node` | `node` | `development_nvm_version` | `development_node_version` (`26`) |

- The language version is a prefix. When no matching version is installed, the newest match is installed and made the default (`~/.pyenv/version` and nvm's `default` alias). Later patch releases are not installed automatically; run `pyenv install 3.15` or `nvm install 26` to pick them up.
- pyenv compiles Python from source, so the first run takes several minutes. The role installs the build dependencies from the pyenv wiki.
- To update pyenv or nvm themselves, bump the release tag variable and rerun with `--tags python` or `--tags node`.
- The shell integration lines are in the `~/.zshrc` template of the `shell` role, not added by the tools' own installers. They do nothing when a tool is absent. Rerun with `--tags shell` after changing them.

### Rust (rustup)

The `development` role installs [rustup](https://rustup.rs) for your user when `development_rust` is true (tag `rust`), with `RUSTUP_HOME` in `~/.rustup` and `CARGO_HOME` in `~/.cargo`.

- When rustup is missing, the official `rustup-init` binary is downloaded from static.rust-lang.org, checked against its published SHA-256, run with `--no-modify-path`, and deleted. It installs the `development_rust_toolchain` toolchain (`stable`) with the `default` profile (rustc, cargo, rustfmt, clippy, and docs) and the components in `development_rust_components` (`rust-analyzer` and `rust-src`).
- On later runs the role installs the toolchain or components if they are missing and makes the configured toolchain rustup's default. It does not update anything; run `rustup update` for new Rust releases. rustup also updates itself.
- An existing rustup in `~/.cargo` is adopted as is.
- `~/.zshrc` sources `~/.cargo/env`, which puts `~/.cargo/bin` on `PATH`. That directory holds rustup, cargo, rustc, and anything installed with `cargo install`. Open a new terminal, or rerun with `--tags shell`, after the first install.
- The role installs `build-essential` (rustc needs the system linker), `pkg-config`, and `libssl-dev`, which crates such as `openssl-sys` need.

### wasm-pack

The `development` role installs [wasm-pack](https://github.com/drager/wasm-pack), which builds Rust crates into WebAssembly packages for JavaScript, when both `development_rust` and `development_wasm_pack` are true (tags `rust` and `wasm-pack`). It runs `cargo install wasm-pack --locked` when `~/.cargo/bin/wasm-pack` is missing, so the first run compiles it from crates.io and takes a few minutes. wasm-pack adds the `wasm32-unknown-unknown` Rust target itself the first time it builds. To update it, run `cargo install wasm-pack --locked` again. Remove it with `cargo uninstall wasm-pack`.

### D2

The `development` role installs [D2](https://d2lang.com) (`d2`), a language that turns text descriptions into diagrams, when `development_d2` is true (tag `d2`). It is installed from the official `.deb` on GitHub, one of the methods in D2's install guide, verified against `development_d2_sha256`, when it is missing or older than `development_d2_version`; a newer installed version is never downgraded. The package puts `d2` in `/usr/bin` and adds a man page (`man d2`). D2 does not update itself, so to update it run `scripts/d2-latest-release.sh`, review the release notes, paste its output into `roles/development/defaults/main.yml`, and run `./setup.sh --tags d2`. Remove it with `sudo apt remove d2`.

### GitHub CLI, Azure CLI, and kubectl

The `development` role installs these CLIs from their vendors' official APT repositories, so APT updates them with the rest of the system:

| Tool | Package | Switch | Tag | Repository |
| --- | --- | --- | --- | --- |
| `gh` | `gh` | `development_github_cli` | `gh` | [cli.github.com](https://github.com/cli/cli/blob/trunk/docs/install_linux.md), suite `stable` |
| `az` | `azure-cli` | `development_azure_cli` | `az` | [packages.microsoft.com](https://learn.microsoft.com/cli/azure/install-azure-cli-linux), suite for the running Ubuntu release |
| `kubectl` | `kubectl` | `development_kubectl` | `kubectl` | [pkgs.k8s.io](https://kubernetes.io/docs/tasks/tools/install-kubectl-linux/), one repository per Kubernetes minor release |

All three use the `apt_repository` helper role (see [Third-party APT repositories](#third-party-apt-repositories)). Each keyring in `/etc/apt/keyrings` must contain every fingerprint listed in `development_*_gpg_fingerprints`, or the run stops. When a vendor rotates its keys, delete the keyring, update the fingerprint list from the vendor's install page, and rerun with the tool's tag.

Sign in once with `gh auth login` and `az login`; the role does not handle credentials.

kubectl comes from the Kubernetes repository for the minor release in `development_kubectl_version` (`v1.37`). APT installs patch releases of that minor. kubectl supports clusters up to one minor version older or newer, so to move to another minor release, change the variable and rerun with `--tags kubectl`; the repository entry is updated and kubectl is upgraded. The Kubernetes project extends its signing key's expiry date instead of replacing the key, so the role downloads the key on every run and replaces the keyring only when the fingerprint still matches. Cluster credentials in `~/.kube/config` are never managed by this repository.

The Oh My Zsh `kubectl` plugin is enabled in the `shell` role's default plugin list. It adds kubectl completion and aliases such as `k`, `kgp` (`kubectl get pods`), and `kaf` (`kubectl apply -f`), and does nothing when kubectl is not installed. Rerun with `--tags shell` to apply it.

gh extensions listed in `development_github_cli_extensions` are installed for your user, in `~/.local/share/gh/extensions`, when missing. By default this is [`github/gh-stack`](https://github.com/github/gh-stack), which adds `gh stack` for stacked pull requests. Installing does not need `gh auth login`. Ansible does not update extensions; run `gh extension upgrade --all`. Removing an entry from the list does not uninstall it; run `gh extension remove <name>`.

### Bicep

The `development` role installs [Bicep](https://learn.microsoft.com/azure/azure-resource-manager/bicep/overview) when both `development_azure_cli` and `development_bicep` are true (tag `bicep`). It runs `az bicep install`, Microsoft's recommended method for Azure CLI users, which downloads the latest release for your user to `~/.azure/bin/bicep`. The role skips this when that file already exists, so it does not update Bicep; run `az bicep upgrade`, which `az` also suggests when a newer version is out. `az bicep build`, `az bicep lint`, and `az deployment` with a `.bicep` file use the same copy.

`~/.zshrc` appends `~/.azure/bin` to `PATH` when the directory exists, so `bicep` also works on its own. Open a new terminal, or rerun with `--tags shell`, after the first install. Remove Bicep with `az bicep uninstall`.

## Docker

The `docker` role (`install_docker`, tag `docker`) installs Docker Engine, Buildx, and the Compose plugin (`docker compose`) from Docker's official APT repository, enables the `docker` and `containerd` services, and adds you to the `docker` group.

- Docker's signing key is saved to `/etc/apt/keyrings/docker.asc` and checked against the fingerprint in `docker_gpg_fingerprint`. A mismatch stops the run. If Docker rotates its key, verify the new fingerprint against Docker's documentation before updating the variable.
- If Ubuntu's own Docker packages (such as `docker.io` or `docker-compose-v2`) are installed, the role stops and lists them instead of removing them. Remove them with `sudo apt remove ...`; images and volumes in `/var/lib/docker` are kept.
- Membership of the `docker` group is equivalent to root access. Set `docker_add_user_to_group: false` to use `sudo docker` instead. Group changes apply at your next login; run `newgrp docker` to use them in the current shell.
- Container logs are capped at 50 MB per container (5 rotated files of 10 MB) through `docker_daemon_config`, which is written to `/etc/docker/daemon.json`. Changing it restarts Docker, which stops running containers. Existing containers keep their old log settings until they are recreated (for example `docker compose up -d --force-recreate`).
- On the first check-mode run, the repository does not exist yet, so the package, service, and group tasks are skipped with a note.

After the first apply and a new login, verify with:

```bash
docker run --rm hello-world
docker compose version
```

## Tailscale

The `tailscale` role (`install_tailscale`, tag `tailscale`) installs [Tailscale](https://tailscale.com) from Tailscale's official APT repository, the same one its install script (`https://tailscale.com/install.sh`) adds, and APT keeps it updated. The repository is the one for the running Ubuntu release. The role uses the `apt_repository` helper role (see [Third-party APT repositories](#third-party-apt-repositories)), so the keyring in `/etc/apt/keyrings/tailscale.gpg` must contain the fingerprint in `tailscale_gpg_fingerprints`. Tailscale does not publish that fingerprint, so it is the one the key had when it was added here; if the check ever fails, find out why before replacing it. The install script's `tailscale-archive-keyring` package is not installed. The role also keeps the `tailscaled` service enabled and running.

The role does not sign in or handle auth keys. After the first install, connect this machine to your tailnet:

```bash
sudo tailscale up
```

To run `tailscale` commands without `sudo`, run `sudo tailscale set --operator=$USER` once.

## Applications

The `applications` role (`install_applications`, tag `applications`) installs desktop applications for your user. Each application has its own switch and tag.

| Application | Switch | Tag | Source |
| --- | --- | --- | --- |
| Zed | `applications_zed` | `zed` | Official stable tarball from zed.dev |
| Ferdium | `applications_ferdium` | `ferdium` | Official `.deb` from GitHub releases, pinned and checksum-verified |
| Ghostty | `applications_ghostty` | `ghostty` | Ubuntu archive (universe), updated by APT |
| KeePassXC | `applications_keepassxc` | `keepassxc` | Ubuntu archive (universe), updated by APT |
| Beekeeper Studio | `applications_beekeeper_studio` | `beekeeper-studio` | Official APT repository (deb.beekeeperstudio.io), updated by APT |
| Azure Storage Explorer | `applications_storage_explorer` | `storage-explorer` | Snap Store, published by Microsoft, updated by snapd |
| T3 Code | `applications_t3code` | `t3code` | Official `.deb` from GitHub releases, checksum-verified, then updates itself |
| Pinta | `applications_pinta` | `pinta` | Snap Store, linked from Pinta's README, updated by snapd |
| AFFiNE | `applications_affine` | `affine` | Official `.deb` from GitHub releases (x86_64 only), checksum-verified |
| LibreOffice | `applications_libreoffice` | `libreoffice` | Ubuntu archive, updated by APT |
| espanso | `applications_espanso` | `espanso` | Official `.deb` from GitHub releases (x86_64 only), pinned and checksum-verified |
| Google Chrome | `applications_chrome` | `chrome` | Official APT repository (dl.google.com), updated by APT |
| Antigravity | `applications_antigravity` | `antigravity` | Official Linux tarball, checksum-pinned, unpacked into `/opt/antigravity` |
| Paseo | `applications_paseo` | `paseo` | Official `.deb` from GitHub releases (x86_64 only), pinned and checksum-verified |

**Zed** is installed the same way as Zed's official install script: unpacked into `~/.local/zed.app`, with a `zed` command in `~/.local/bin` and a desktop entry in `~/.local/share/applications`. Ansible downloads it only when it is missing; after that Zed updates itself. An existing install made with the official script is adopted as is. The download is verified by HTTPS only, the same as the official script.

Zed settings are managed in `~/.config/zed/settings.json`. Rerun with `--tags zed-settings` (or `--tags zed-extensions`) to apply only these.

- Extensions are listed in `applications_zed_extensions` (extension IDs from [zed.dev/extensions](https://zed.dev/extensions)) and written to the `auto_install_extensions` setting. Zed installs any missing ones the next time it starts, and updates them itself.
- Other top-level settings are in `applications_zed_settings_managed`. By default this sets the Catppuccin Frappé theme for dark mode, One Light for light mode, and the Catppuccin Frappé icon theme (from the `catppuccin` and `catppuccin-icons` extensions).
- `settings.json` may contain comments, so the role does not rewrite it. It keeps these settings in one block between `// BEGIN` and `// END ubuntu-dev-env-setup: Zed settings` markers right after the opening `{`, and leaves the rest of the file alone. It never prints the file's values, which may include credentials.
- If a managed setting is also set elsewhere in the file, the run stops and names it without changing the file; delete it there, then rerun.
- Changing the theme in Zed's UI edits the managed block, and the next run changes it back. Change `applications_zed_settings_managed` instead.
- Removing an ID from the list does not uninstall the extension; uninstall it from Zed's Extensions page.
- "TypeScript Language Server" is the `tsgo` extension (TypeScript 7's native server). Which TypeScript servers Zed runs is controlled by the `language_servers` setting for TypeScript in Zed.

**Ghostty** is installed from the Ubuntu archive and, with `applications_ghostty_default: true`, made the default terminal:

- `~/.config/xdg-terminals.list` names Ghostty for `xdg-terminal-exec`, which GNOME uses for Ctrl+Alt+T, Nautilus's "Open in Terminal", and apps that run in a terminal. It overrides Ubuntu's default (Ptyxis) for your user only; if Ghostty is removed, Ptyxis is used again. The role owns this file and overwrites manual edits.
- Ghostty is registered and selected as the system-wide `x-terminal-emulator` alternative, used by older applications and Debian tools. Run `sudo update-alternatives --config x-terminal-emulator` to pick another.

Set `applications_ghostty_default: false` to install Ghostty without changing the default; the role then leaves both settings as they are.

**KeePassXC** opens KeePass (`.kdbx`) password databases. The role installs `keepassxc-full`, which includes browser integration, the SSH agent, and the other network features. Set `applications_keepassxc_package: keepassxc-minimal` to leave those out; the two packages conflict, so APT replaces one with the other. The role installs only the application; it never manages databases, key files, or master passwords. Browser integration is turned on in KeePassXC's settings and needs the KeePassXC-Browser extension in each browser.

**Beekeeper Studio** (Community Edition) is a SQL editor and database manager. It is installed from the vendor's APT repository through the `apt_repository` helper role, with its key checked against the fingerprint in `applications_beekeeper_studio_gpg_fingerprints`. Beekeeper does not publish that fingerprint, so it is the one the key had when it was added here; if the check ever fails, find out why before replacing it. The package's own install script would add the repository with `apt-key`, which Ubuntu 26.04 no longer has, so only the role's entry exists. Saved connections and passwords stay in Beekeeper Studio's own settings and are never managed here.

**Azure Storage Explorer** is installed from the Snap Store, which is Microsoft's recommended method on Linux. The snap includes its dependencies (such as .NET) and snapd updates it automatically. The role also connects the snap's `password-manager-service` interface, as Microsoft's instructions require, so Storage Explorer can keep sign-ins in the GNOME keyring. Sign in from the app; Azure credentials are never managed here. The channel is `applications_storage_explorer_channel` (`latest/stable`); it applies to new installs only.

**T3 Code** is a desktop app for working with coding agents such as Claude Code and Codex. It is installed from the official `.deb` on GitHub, verified against `applications_t3code_sha256`, when it is missing or older than `applications_t3code_version`. After that the app updates itself, asking for your password to install each update; a newer installed version is never downgraded. To raise the minimum version for new machines, run `scripts/t3code-latest-release.sh`, review the release notes, and paste its output into `roles/applications/defaults/main.yml`. Nightly pre-releases are not used. T3 Code needs at least one agent CLI that is installed and signed in, such as Claude Code from the `ai_tools` role. The desktop app sets up its `t3` command on first launch (**Settings → About → t3 command**).

**Pinta** is a simple image editor. It is no longer in the Ubuntu archive, and its GitHub releases have no Linux packages, so it is installed from the Snap Store package that Pinta's README links (Flathub is the other option it lists). The snap is published by a community packager rather than a verified account; snapd keeps it updated. `applications_pinta_channel` is `latest/stable` (Pinta 3); `gtk3/stable` has Pinta 2. The channel applies to new installs only.

**AFFiNE** is a knowledge base combining documents, whiteboards, and databases. It is installed from the official `.deb` on GitHub, verified against `applications_affine_sha256`, when it is missing or older than `applications_affine_version`; a newer installed version is never downgraded. AFFiNE publishes the `.deb` only for x86_64, so the run stops on other architectures unless `applications_affine` is false. To raise the version, run `scripts/affine-latest-release.sh`, review the release notes, and paste its output into `roles/applications/defaults/main.yml`. Beta and canary pre-releases are not used. Workspaces and any AFFiNE Cloud sign-in stay in the app and are never managed here.

**LibreOffice** is installed from the Ubuntu archive: the whole suite (Writer, Calc, Impress, Draw, Math, and Base) with GNOME and GTK 4 integration, listed in `applications_libreoffice_packages`. Recommended packages are skipped, but `libreoffice-java-common` is listed so the features that need Java (some Base functions and Java extensions) can use the JDK from the base role. The list adds the Carlito, Caladea, and Liberation fonts, which have the same metrics as Calibri, Cambria, Arial, Times New Roman, and Courier New, so Microsoft Office documents keep their layout.

**espanso** is a text expander: it replaces typed triggers such as `:date` with their expansions in any application. It is installed from the official `.deb` on GitHub, verified against `applications_espanso_sha256`, when it is missing or older than `applications_espanso_version`; a newer installed version is never downgraded. espanso does not update itself, so to update it run `scripts/espanso-latest-release.sh`, review the release notes, paste its output into `roles/applications/defaults/main.yml`, and run `./setup.sh --tags espanso`. Only x86_64 packages are published.

- `applications_espanso_variant` picks the build for your desktop session: `wayland` (the default, matching Ubuntu's GNOME session) or `x11`. The two packages both provide `/usr/bin/espanso`, so to switch, run `espanso service unregister` and remove the installed package first; the run stops with these instructions if the other variant is installed.
- The Wayland build reads keyboard input directly from `/dev/input`, so `/usr/bin/espanso` has the `cap_dac_override` capability in its permitted set, as espanso's instructions require. The role checks it on every run. espanso's Wayland support is marked experimental; on GNOME, expansions that go through the clipboard cause a brief flicker.
- The role registers espanso as a systemd user service, so it starts at login. After the first install, run `espanso start` or log in again.
- On Wayland, espanso cannot detect the keyboard layout. For a layout other than US English, set `keyboard_layout` in `~/.config/espanso/config/default.yml`. Snippets and configuration in `~/.config/espanso` are your own and are never managed here. After connecting a new keyboard, run `espanso restart`.

**Google Chrome** (stable) is installed from Google's APT repository through the `apt_repository` helper role. Google adds a new signing subkey every year, so the key is downloaded on every run and must still contain the primary key fingerprint in `applications_chrome_gpg_fingerprints`, which Google publishes at [google.com/linuxrepositories](https://www.google.com/linuxrepositories/). The package would otherwise write its own `google-chrome.sources` with a separate keyring, which APT rejects alongside the role's entry, so the role sets `repo_add_once="false"` in `/etc/default/google-chrome` and removes any entry an earlier install wrote. Sign-ins and sync stay in Chrome and are never managed here.

**Antigravity** is Google's agent-first desktop app ([download page](https://antigravity.google/download/linux)). Google offers it for Linux only as a tarball, with no APT repository or published checksum, so the role downloads `applications_antigravity_version` and checks it against `applications_antigravity_sha256`, a hash taken from a reviewed download. It is unpacked into `/opt/antigravity/<version>`, `/opt/antigravity/current` points at it, and older versions are removed. The role sets the bundled `chrome-sandbox` helper to setuid root, because Ubuntu's AppArmor blocks the user namespaces Electron otherwise uses for its sandbox. It links `antigravity-app` into `/usr/local/bin` and adds a desktop entry with the icon taken from the bundle. The tarball build does not update itself: to update, copy the new tarball URL from the download page, download it, check it with `sha256sum`, and change the version and hash in `roles/applications/defaults/main.yml`. Only x64 has a pinned hash; on ARM64 the role stops until you add one. Sign-ins stay in the app and are never managed here.

**Paseo** ([paseo.sh](https://paseo.sh)) is a desktop app for running and managing coding agents. It is installed from the official `.deb` on GitHub, verified against `applications_paseo_sha256`, when it is missing or older than `applications_paseo_version`; a newer installed version is never downgraded. Only x86_64 is published. To raise the minimum version, run `scripts/paseo-latest-release.sh`, review the release notes, and paste its output into `roles/applications/defaults/main.yml`. Nightly pre-releases are not used.

**Ferdium** is installed from the official `.deb` on GitHub, pinned to `applications_ferdium_version` and verified against `applications_ferdium_sha256` in `roles/applications/defaults/main.yml`. The download goes to a temporary directory and is deleted after installation. It does not update itself, and Ferdium shows untrusted web content, so keep it current:

```bash
scripts/ferdium-latest-release.sh   # prints version and checksums as YAML
```

Review the release notes, paste the output into `roles/applications/defaults/main.yml`, and run `./setup.sh --tags ferdium`. A newer installed version is never downgraded. A checksum mismatch stops the run before anything is installed.

To add an application, create `roles/applications/tasks/<app>.yml`, import it from `roles/applications/tasks/main.yml` with its own `when` switch and tag, and add the switch to `roles/applications/defaults/main.yml`.

## AI tools

The `ai_tools` role (`install_ai_tools`, tag `ai_tools`) installs command-line AI coding tools for your user. Each tool has its own switch and tag.

| Tool | Switch | Tag | Command | Installer |
| --- | --- | --- | --- | --- |
| Claude Code | `ai_tools_claude` | `claude` | `claude` | `https://claude.ai/install.sh` |
| Codex | `ai_tools_codex` | `codex` | `codex` | `https://chatgpt.com/codex/install.sh` |
| Antigravity CLI | `ai_tools_agy` | `agy` | `agy` | `https://antigravity.google/cli/install.sh` |

Each tool is installed with its official install script only when its command is missing from `~/.local/bin`; afterwards the tool updates itself. Each installer verifies the checksum of the binary it downloads (SHA-256 for Claude Code and Codex, SHA-512 from Google's release manifest for the Antigravity CLI). The scripts themselves are fetched over HTTPS and deleted after use. They run with `~/.local/bin` on `PATH`, so they do not edit `~/.zshrc` or other startup files. The Codex installer runs with `NON_INTERACTIVE=1`, which skips its optional prompts.

### Desktop apps

The `ai_tools` role also installs the official desktop apps from their vendors' APT repositories. Both are early releases on Linux.

| App | Package | Switch | Tag | Status |
| --- | --- | --- | --- | --- |
| Claude Desktop | `claude-desktop` | `ai_tools_claude_desktop` | `claude-desktop` | Beta, [install docs](https://code.claude.com/docs/en/desktop-linux) |
| ChatGPT (with Codex) | `chatgpt` | `ai_tools_chatgpt_desktop` | `chatgpt` | Preview, [install docs](https://learn.chatgpt.com/codex/linux/linux-app) |

- Neither app updates itself; APT updates them with the rest of the system.
- Both packages register their vendor's repository when installed. This role manages that repository entry itself, and both packages leave an existing entry alone, so no duplicate is created.
- Claude Desktop is installed with its recommended packages (QEMU, OVMF, and virtiofsd), and your user is added to the `kvm` group, so Cowork can run its virtual machine. Log out and back in afterwards. Set `ai_tools_claude_desktop_kvm_group: false` to skip the group.
- OpenAI does not publish a download URL for the ChatGPT repository key, so the role installs a copy extracted from the package, `roles/apt_repository/files/chatgpt-archive-keyring.asc`. It is checked against the pinned fingerprint like the other keys.

Log in to the command-line tools by running `claude`, `codex`, or `agy`, and to the desktop apps when you first open them. Credentials stay in `~/.claude` and `~/.codex` and are never managed by this repository. Copies that Zed downloads for its agent panel are separate and managed by Zed.

## Third-party APT repositories

`roles/apt_repository` is a helper role, not listed in `playbook.yml`. Other roles import it to add a signed vendor repository and install packages from it. It downloads or copies the keyring into `/etc/apt/keyrings`, stops unless the keyring contains every pinned fingerprint, supports flat repositories (a suite ending in `/` and no components), writes `/etc/apt/sources.list.d/<name>.sources`, and installs the packages. Its variables are documented in `roles/apt_repository/defaults/main.yml`. A keyring that fails the check is left in place so later runs keep failing until you inspect and remove it. With `apt_repository_key_refresh`, the key is instead downloaded on every run to a staging file next to the keyring and copied over it only after its fingerprints pass. When the repository entry changes, for example to a new versioned URI, its packages are upgraded to the newest version it offers.

## Inventory an existing machine

`scripts/inventory.py` lists what is installed and customised on the current machine, to help decide what to add to this setup. It only reads: it needs no sudo and changes nothing.

```bash
scripts/inventory.py
```

It writes a Markdown report to `inventory/<hostname>-<timestamp>.md` (ignored by Git, readable only by you) covering:

- Manually installed APT packages, with first-install date, whether they were added after the OS install, and the repository they came from
- APT sources (credentials in URIs are masked)
- Snap and Flatpak applications
- GNOME Shell extensions (system or user, enabled or not)
- VS Code and Zed extensions
- Commands in `~/.local/bin`
- Customised GNOME settings from `dconf dump` for selected paths, without window state, automatic bookkeeping, or keys that may hold secrets

The "In repo" column marks items whose name already appears in the roles, `group_vars`, `playbook.yml`, `setup.sh`, or `requirements.yml`. Review the report and add only what you want; do not install everything it lists.

## Update and troubleshoot

Pull reviewed changes with `git pull --ff-only`, review the package lists and profile, preview with check mode, then rerun the setup. The base role requests package presence and leaves routine system upgrades to Ubuntu.

The base role refreshes the APT index when it is more than an hour old. If APT still cannot locate a package, verify its name and enabled repositories. If another package manager holds the lock, wait for it to finish before retrying. For Ansible diagnostics, rerun with `./setup.sh -v`. To inspect playbook syntax after bootstrap, use `ansible-playbook playbook.yml --syntax-check`. `ansible.cfg` supplies the inventory, the Python interpreter, and YAML-formatted task results.

If a task fails with `Timed out waiting for become success or become password prompt`, Ansible is using `sudo-rs`, the default `sudo` on Ubuntu 26.04, whose prompt it cannot detect. `ansible.cfg` sets `become_exe = /usr/bin/sudo.ws` (classic sudo from the `sudo` package, which `setup.sh` installs if missing) to avoid this without changing the system default.

Run `./setup.sh` as your normal user. It refuses to run as root, because user-scoped roles must target your account.
