# deb-to-arch

A Fish script (`deb-to-arch.fish`) that converts Debian (`.deb`) packages into installable Arch Linux packages (`.pkg.tar.zst`) without requiring `fakeroot`, `makepkg`, or `sudo` during conversion.

## What It Does

- Extracts `.deb` archives (`control.tar.*` and `data.tar.*` in any supported compression) using `bsdtar`.
- Converts Debian `control` metadata (`Package`, `Version`, `Architecture`, `Description`, `Homepage`, `Maintainer`, `conffiles`) into an Arch `.PKGINFO` and generates `.MTREE` with `root:root` ownership.
- Normalizes Debian paths to match Arch's usr-merge layout (`/bin`, `/sbin`, `/usr/sbin` → `/usr/bin`; `/lib`, `/lib64`, `/usr/lib64` → `/usr/lib`; `/var/run`, `/var/lock` → `/run`, `/run/lock`) to avoid `filesystem` conflicts.
- Maps common Debian dependencies to Arch equivalents and checks unknown names offline against `pacman`, warning about any unmapped dependencies rather than writing broken ones.
- Optionally wraps Debian maintainer scripts (`preinst`, `postinst`, `prerm`, `postrm`) into an Arch `.INSTALL` file (`--scripts`).

## Requirements

- `fish`
- `libarchive` (`bsdtar`)
- `gzip`, `zstd` (and `xz` if using `-c xz`)
- Standard core utilities (`find`, `sort`, `awk`, `date`, `realpath`, `mktemp`, `base64`)
- `pacman` (for offline dependency verification and package installation)

## Usage

```fish
./deb-to-arch.fish [options] <package.deb>
```

### Quick Start

```fish
# Convert a .deb file into a .pkg.tar.zst in the current directory
./deb-to-arch.fish ./app_1.2.3_amd64.deb

# Install the generated package
sudo pacman -U ./app-1.2.3-1-x86_64.pkg.tar.zst
```

### Options

| Option | Description |
| --- | --- |
| `-o, --output <path>` | Output file path or directory (default: current directory) |
| `-c, --compression <fmt>` | Compression format: `zst` (default), `xz`, `gz`, or `none` |
| `-n, --no-deps` | Omit all dependencies from `.PKGINFO` |
| `-s, --scripts` | Wrap Debian maintainer scripts into Arch `.INSTALL` |
| `-e, --edit` | Open `.PKGINFO` in `$EDITOR` before packing |
| `-i, --install` | Run `sudo pacman -U` on the resulting package immediately |
| `-k, --keep-temp` | Keep the temporary staging directory for inspection |
| `-h, --help` | Show help text |

### Examples

```fish
# Convert and save to a specific directory
./deb-to-arch.fish -o ~/pkgs ./app_1.2.3_amd64.deb

# Convert, review .PKGINFO in $EDITOR, and install right away
./deb-to-arch.fish -e -i ./app_1.2.3_amd64.deb

# Convert without dependencies and include Debian maintainer scripts
./deb-to-arch.fish --no-deps --scripts ./app_1.2.3_amd64.deb
```
