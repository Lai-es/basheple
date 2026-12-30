<div align="center">

<h1><img src="assets/basheple-banner.svg" alt="Bash-eple" width="600"></h1>

<em><b>Bash</b> h<b>elpe</b>rs, timers, styling, aliases</em>

</div>

Comprehensive shell startup helper, providing styling, banners, package checks, aliases, and simple timing
helpers for Bash that are sourced via your .bashrc. External packages are used and have smart defaults in their absence.

The package exists for the convenience of the author but may suffice for others, too. Feel free to open an issue if problems arise.

## Installation/Update

The installer downloads the current release files into
`~/.local/share/basheple` and adds a managed source block to `~/.bashrc`:

```bash
curl -fsSL https://raw.githubusercontent.com/Lai-es/basheple/main/install.sh | bash
```

The installer downloads:

- `lib/functions.sh`, the Bash functions and startup configuration.
- `lib/success-box`, the `boxes` design used by boxed banners.

Reload the shell after installation:

```bash
source ~/.bashrc
```

To remove the package and its managed `.bashrc` block:

```bash
curl -fsSL https://raw.githubusercontent.com/Lai-es/basheple/main/install.sh | bash -s -- uninstall
```

The installer creates timestamped `.bashrc` backups before changing the file.
It supports either `curl` or `wget` for downloads. Standard marker-delimited
Conda and Mamba initialization blocks are saved and removed during install so
their shell hooks can load on first use; uninstall restores the saved blocks.

## Dependencies/Downloads

The startup package check looks for these commands:

[`lolcat`](https://github.com/busyloop/lolcat), [`figlet`](https://github.com/cmatsuoka/figlet), [`boxes`](https://github.com/ascii-boxes/boxes), [`fortune`](https://github.com/shlomif/fortune-mod), [`cowsay`](https://github.com/piuccio/cowsay), [`eza`](https://github.com/eza-community/eza), [`zoxide`](https://github.com/ajeetdsouza/zoxide), `tput`.

Missing commands are reported when Bash starts, along with a prompt to install
the unavailable packages.

To skip the startup package checks, source the library with `-q` or
`--quiet`:

`source "$HOME/.local/share/basheple/functions.sh" --quiet`

The fortune cow still displays in quiet mode. To skip it, source the library
with `--no-cow`:

`source "$HOME/.local/share/basheple/functions.sh" --no-cow`

## Functions

### Startup behavior

On every tenth startup, the library checks and offers to install
missing packages when a supported package manager is available. When `fortune`,
`cowsay`, and `lolcat` are installed, it prints a random fortune in a random
cow's speech bubble with colored message text. Otherwise, it falls back to a
plain `fortune` and `cowsay` pipeline, if present.

### Lazy Conda and Mamba initialization

When a Conda installation is detected, the library defines `conda` and `mamba`
wrappers without loading their shell hooks at startup. The Conda hook loads on
the first `conda` command, and the Mamba hook loads on the first `mamba`
command. Standard installations under `~/miniforge3`, `~/miniconda3`, and
`~/anaconda3` are detected automatically. Set `BASHEPLE_CONDA_PREFIX`
before sourcing the library to use a custom installation path.

The installer removes standard `conda init` and Mamba initialization blocks
from `.bashrc`, saving them under `~/.local/share/basheple/`. Uninstall
restores those blocks so Conda and Mamba initialization returns to its
pre-install behavior.

### Command-not-found

When `wget` is available and `/etc/bash.command-not-found` does not exist, the
missing-packages prompt on startup also offers to install the command-not-found package
from [hkbakke/bash-insulter](https://github.com/hkbakke/bash-insulter). The
package is sourced when it is available.

### Banners

All banners are centered in the terminal.

- `success_banner "message"` prints a green success banner.
- `fail_banner "message"` prints a red failure banner.
- `log_banner "message"` prints a neutral log banner.

When `boxes` is available, the banner functions use the configured box styles.
Otherwise they fall back to plain colored text, so the functions remain usable
without the optional `boxes` package.

### Timers

- `script_start` (re)sets the script timer.
- `print_script_time` prints elapsed time since the script timer started.
	If `script_start` was not called, it displays an additional warning, as the time began tracking since beginning of the bash session.
- `step_start` starts a step and saves the duration of the previous step.
- `print_step_time` prints the previous step number and duration.

### Aliases and helpers

Alias   | Usage         
------- | -----------------
`ls`    | Lists files in a long, human-readable format, grouping directories first. Uses `eza` when available and falls back to GNU `ls`.
`pwd`           | Prints the path of the current directory.
`..`    | Changes to the parent directory and lists its contents.
`...`   | Changes two levels up and lists the contents.
`sl`    | for `ls` typos ;).
`clear` | Clears the terminal; when `figlet` and `lolcat` are available, also prints "Clear!" with styling. 
`cl`    | Clears the terminal, adds a blank line, and lists the current directory.
`lsa`   | Lists all files, including hidden files except `.` and `..`.
`lc`    | Counts lines from files or standard input.    
`fc`	  | Counts files in the current directory
`c`     | Clears the terminal.
`mv`    | Runs `mv` in verbose mode and prompts before overwriting.    
`cp`    | Runs `cp` in verbose mode and prompts before overwriting.    
`cdl`   | Changes to the specified directory and lists its contents.
`gls`   | Runs `git status`.

## Testing

Run the verbose test suite from the repository root:

```bash
bash tests/test.sh
```

The tests use a temporary home directory and mocked download/dependency
commands. They cover installer installation, update, and uninstall behavior;
lazy Conda/Mamba initialization; package detection; boxed and fallback
banners; text helpers; aliases; and all timer formatting branches. No real
`.bashrc` or installed package files are changed.
