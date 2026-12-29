#!/usr/bin/env fish
# deb-to-arch.fish — Convert a Debian (.deb) package into an installable Arch Linux package (.pkg.tar.zst).

function print_usage
    echo "Usage: "(status basename)" [options] <package.deb>"
    echo ""
    echo "Convert a Debian (.deb) archive into an installable Arch Linux package."
    echo ""
    echo "Options:"
    echo "  -o, --output <path>       Output file path or directory (default: current directory)"
    echo "  -c, --compression <fmt>   Compression format: zst (default), xz, gz, none"
    echo "  -n, --no-deps             Omit all dependencies from .PKGINFO"
    echo "  -s, --scripts             Wrap Debian maintainer scripts into Arch .INSTALL"
    echo "  -e, --edit                Open generated .PKGINFO in \$EDITOR before packing"
    echo "  -i, --install             Install the resulting package with sudo pacman -U"
    echo "  -k, --keep-temp           Keep temporary working directory for inspection"
    echo "  -h, --help                Show this help message"
    echo ""
    echo "Example:"
    echo "  "(status basename)" ./app_1.2.3_amd64.deb"
    echo "  sudo pacman -U ./app-1.2.3-1-x86_64.pkg.tar.zst"
end

function _use_color
    test -t 2; and not set -q NO_COLOR
end

function log_info
    set -l msg (string join ' ' -- $argv)
    if _use_color
        set -l c_prefix (set_color --bold green)
        set -l c_reset (set_color normal)
        printf '%s==>%s %s\n' "$c_prefix" "$c_reset" "$msg" >&2
    else
        printf '==> %s\n' "$msg" >&2
    end
end

function log_warn
    set -l msg (string join ' ' -- $argv)
    if _use_color
        set -l c_prefix (set_color --bold yellow)
        set -l c_reset (set_color normal)
        printf '%s==> WARNING:%s %s\n' "$c_prefix" "$c_reset" "$msg" >&2
    else
        printf '==> WARNING: %s\n' "$msg" >&2
    end
end

function log_err
    set -l msg (string join ' ' -- $argv)
    if _use_color
        set -l c_prefix (set_color --bold red)
        set -l c_reset (set_color normal)
        printf '%s==> ERROR:%s %s\n' "$c_prefix" "$c_reset" "$msg" >&2
    else
        printf '==> ERROR: %s\n' "$msg" >&2
    end
end

function check_pipestatus
    set -l statuses $argv
    for st in $statuses
        if test "$st" -ne 0
            return 1
        end
    end
    return 0
end

function map_arch --argument-names deb_arch
    switch (string lower -- (string trim -- "$deb_arch"))
        case amd64
            echo x86_64
        case all ''
            echo any
        case arm64
            echo aarch64
        case armhf
            echo armv7h
        case armel
            echo arm
        case i386
            echo i686
        case riscv64
            echo riscv64
        case ppc64el
            echo ppc64le
        case s390x
            echo s390x
        case '*'
            log_warn "Unrecognized Debian architecture '$deb_arch'; passing through as-is."
            echo "$deb_arch"
    end
end

function normalize_pkgname --argument-names raw_name
    set -l name (string lower -- (string trim -- "$raw_name"))
    set name (string replace -ra -- '[^a-z0-9@._+-]' '-' "$name")
    set name (string replace -r -- '^[.-]+' '' "$name")
    echo "$name"
end

function normalize_pkgver --argument-names raw_ver
    set -l ver (string trim -- "$raw_ver")
    set -l epoch ''

    if string match -qr -- '^([0-9]+):(.+)$' "$ver"
        set -l m (string match -r -- '^([0-9]+):(.+)$' "$ver")
        set epoch "$m[2]:"
        set ver "$m[3]"
    end

    set -l upstream "$ver"
    set -l pkgrel 1

    if string match -q -- '*-*' "$ver"
        set -l m (string match -r -- '^(.+)-([^-]+)$' "$ver")
        set upstream "$m[2]"
        set -l deb_rel "$m[3]"
        if string match -qr -- '^[0-9]+(\.[0-9]+)?$' "$deb_rel"
            set pkgrel "$deb_rel"
        else
            set -l clean_rel (string replace -ra -- '[^A-Za-z0-9.+_]' '_' "$deb_rel")
            set upstream "$upstream"_"$clean_rel"
            set pkgrel 1
        end
    end

    # Arch pkgver forbids '-', ':', '/', '~', and whitespace.
    set upstream (string replace -ra -- '[-:/~[:space:]]+' '.' "$upstream")
    set upstream (string replace -ra -- '[^A-Za-z0-9.+_]' '_' "$upstream")
    set upstream (string replace -r -- '^\.+' '' "$upstream")

    echo "$epoch""$upstream-$pkgrel"
end

function map_static_dep --argument-names dep
    switch "$dep"
        case libc6 libc6-amd64
            echo glibc
        case zlib1g
            echo zlib
        case libssl3 libssl3t64 libssl1.1
            echo openssl
        case libstdc++6 libgcc-s1 libgcc1
            echo gcc-libs
        case libgtk-3-0 libgtk-3-0t64
            echo gtk3
        case libgtk-4-1
            echo gtk4
        case libglib2.0-0 libglib2.0-0t64
            echo glib2
        case libnss3
            echo nss
        case libnspr4
            echo nspr
        case libasound2 libasound2t64
            echo alsa-lib
        case libatk1.0-0 libatk1.0-0t64 libatk-bridge2.0-0 libatk-bridge2.0-0t64 libatspi2.0-0 libatspi2.0-0t64
            echo at-spi2-core
        case libcairo2 libcairo-gobject2
            echo cairo
        case libcups2 libcups2t64
            echo libcups
        case libdbus-1-3
            echo dbus
        case libdrm2
            echo libdrm
        case libexpat1
            echo expat
        case libgbm1
            echo mesa
        case libgdk-pixbuf-2.0-0 libgdk-pixbuf2.0-0
            echo gdk-pixbuf2
        case libnotify4
            echo libnotify
        case libpango-1.0-0 libpangocairo-1.0-0 libpangoft2-1.0-0
            echo pango
        case libsecret-1-0
            echo libsecret
        case libx11-6 libx11-xcb1
            echo libx11
        case libxcb1 libxcb-dri3-0 libxcb-shm0
            echo libxcb
        case libxcomposite1
            echo libxcomposite
        case libxdamage1
            echo libxdamage
        case libxext6
            echo libxext
        case libxfixes3
            echo libxfixes
        case libxkbcommon0
            echo libxkbcommon
        case libxkbfile1
            echo libxkbfile
        case libxrandr2
            echo libxrandr
        case libxrender1
            echo libxrender
        case libxss1
            echo libxss
        case libxtst6
            echo libxtst
        case libxi6
            echo libxi
        case libxcursor1
            echo libxcursor
        case libxinerama1
            echo libxinerama
        case libxshmfence1
            echo libxshmfence
        case libcurl4 libcurl4t64 libcurl3-gnutls
            echo curl
        case libsqlite3-0
            echo sqlite
        case libxml2
            echo libxml2
        case liblzma5
            echo xz
        case libzstd1
            echo zstd
        case libbz2-1.0
            echo bzip2
        case libreadline8 libreadline8t64
            echo readline
        case libncurses6 libncursesw6 libtinfo6
            echo ncurses
        case libffi8 libffi7
            echo libffi
        case libpcre2-8-0
            echo pcre2
        case libuuid1 libblkid1 libmount1
            echo util-linux-libs
        case libudev1 libsystemd0
            echo systemd-libs
        case libfuse2 libfuse2t64
            echo fuse2
        case libfuse3-3
            echo fuse3
        case libgl1 libegl1 libgles2
            echo libglvnd
        case libvulkan1
            echo vulkan-icd-loader
        case libwayland-client0 libwayland-cursor0 libwayland-egl1
            echo wayland
        case libfontconfig1
            echo fontconfig
        case libfreetype6
            echo freetype2
        case libpng16-16 libpng16-16t64
            echo libpng
        case libjpeg62-turbo libjpeg8
            echo libjpeg-turbo
        case libwebp7
            echo libwebp
        case libpulse0
            echo libpulse
        case libpipewire-0.3-0
            echo pipewire
        case libappindicator3-1 libayatana-appindicator3-1
            echo libayatana-appindicator
        case libgconf-2-4
            echo gconf
        case libvips42
            echo libvips
        case python3
            echo python
        case perl-base
            echo perl
        case gnupg2
            echo gnupg
        case '*'
            return 1
    end
end

function pacman_knows_pkg --argument-names pkg
    if not type -q pacman
        return 1
    end
    command pacman -T -- "$pkg" >/dev/null 2>&1; and return 0
    command pacman -Si -- "$pkg" >/dev/null 2>&1; and return 0
    return 1
end

function resolve_dep_expr --argument-names expr
    # Handle Debian alternatives ("pkg-a | pkg-b") by taking the first resolvable match.
    for alt in (string split '|' -- "$expr")
        set -l token (string trim -- "$alt")
        # Strip version constraint "(>= ...)" and arch qualifier ":any" / ":amd64".
        set token (string replace -r -- '\s*\(.*\)\s*$' '' "$token")
        set token (string replace -r -- ':.*$' '' "$token")
        set token (string lower -- (string trim -- "$token"))
        if test -z "$token"
            continue
        end

        set -l mapped (map_static_dep "$token")
        if test $status -eq 0
            echo "$mapped"
            return 0
        end

        if pacman_knows_pkg "$token"
            echo "$token"
            return 0
        end

        # Try stripping Debian 64-bit time_t suffix (t64) and trailing ABI soname numbers.
        set -l stripped (string replace -r -- 't64$' '' "$token")
        set stripped (string replace -r -- '-[0-9]+(\.[0-9]+)*$' '' "$stripped")
        set stripped (string replace -r -- '[0-9]+$' '' "$stripped")
        if test -n "$stripped" -a "$stripped" != "$token"
            if pacman_knows_pkg "$stripped"
                echo "$stripped"
                return 0
            end
        end
    end
    return 1
end

function merge_dir_into --argument-names root src_rel dst_rel
    set -l src "$root/$src_rel"
    set -l dst "$root/$dst_rel"

    if test -L "$src"
        log_info "Removing conflicting symlink /$src_rel"
        command rm -f -- "$src"
        return 0
    end

    if not test -d "$src"
        return 0
    end

    log_info "Normalizing /$src_rel -> /$dst_rel for Arch filesystem layout"
    command mkdir -m 755 -p -- "$dst"

    set -l entries (command find "$src" -mindepth 1 -maxdepth 1)
    if test (count $entries) -gt 0
        command cp -a -- $entries "$dst"/; or return 1
    end
    command rm -rf -- "$src"
end

function normalize_filesystem --argument-names pkgdir
    # On Arch Linux, these paths are symlinks owned by the 'filesystem' package.
    # Shipping real directories or symlinks at these paths causes pacman conflicts.
    merge_dir_into "$pkgdir" bin usr/bin; or return 1
    merge_dir_into "$pkgdir" sbin usr/bin; or return 1
    merge_dir_into "$pkgdir" usr/sbin usr/bin; or return 1
    merge_dir_into "$pkgdir" lib usr/lib; or return 1
    merge_dir_into "$pkgdir" lib64 usr/lib; or return 1
    merge_dir_into "$pkgdir" usr/lib64 usr/lib; or return 1
    merge_dir_into "$pkgdir" var/run run; or return 1
    merge_dir_into "$pkgdir" var/lock run/lock; or return 1
end

function compute_installed_size --argument-names pkgdir
    # Count uncompressed bytes of regular files, counting hardlinks only once (like makepkg).
    command find "$pkgdir" -type f -printf '%i %s\n' \
        | command awk '!seen[$1]++ { sum += $2 } END { printf "%.0f\n", sum + 0 }'
end

function generate_install_script --argument-names control_dir install_file
    printf '%s\n' \
        '# Generated by deb-to-arch.fish from Debian maintainer scripts' \
        '_deb_run_script() {' \
        '  _arg="$1"' \
        '  _payload="$2"' \
        '  _tmp="$(mktemp /tmp/deb-to-arch-script.XXXXXX)" || return 1' \
        '  printf "%s" "$_payload" | base64 -d > "$_tmp"' \
        '  chmod 700 "$_tmp"' \
        '  "$_tmp" "$_arg"' \
        '  _rc=$?' \
        '  rm -f "$_tmp"' \
        '  return $_rc' \
        '}' \
        '' > "$install_file"

    if test -f "$control_dir/preinst"
        set -l b64 (command base64 -w 0 -- "$control_dir/preinst")
        printf 'pre_install() {\n  _deb_run_script install %s\n}\n\n' "$b64" >> "$install_file"
    end

    if test -f "$control_dir/postinst"
        set -l b64 (command base64 -w 0 -- "$control_dir/postinst")
        printf 'post_install() {\n  _deb_run_script configure %s\n}\n\n' "$b64" >> "$install_file"
    end

    if test -f "$control_dir/prerm" -o -f "$control_dir/preinst"
        echo 'pre_upgrade() {' >> "$install_file"
        if test -f "$control_dir/prerm"
            set -l b64 (command base64 -w 0 -- "$control_dir/prerm")
            printf '  _deb_run_script upgrade %s || return $?\n' "$b64" >> "$install_file"
        end
        if test -f "$control_dir/preinst"
            set -l b64 (command base64 -w 0 -- "$control_dir/preinst")
            printf '  _deb_run_script upgrade %s || return $?\n' "$b64" >> "$install_file"
        end
        printf '}\n\n' >> "$install_file"
    end

    if test -f "$control_dir/postrm" -o -f "$control_dir/postinst"
        echo 'post_upgrade() {' >> "$install_file"
        if test -f "$control_dir/postrm"
            set -l b64 (command base64 -w 0 -- "$control_dir/postrm")
            printf '  _deb_run_script upgrade %s || return $?\n' "$b64" >> "$install_file"
        end
        if test -f "$control_dir/postinst"
            set -l b64 (command base64 -w 0 -- "$control_dir/postinst")
            printf '  _deb_run_script configure %s || return $?\n' "$b64" >> "$install_file"
        end
        printf '}\n\n' >> "$install_file"
    end

    if test -f "$control_dir/prerm"
        set -l b64 (command base64 -w 0 -- "$control_dir/prerm")
        printf 'pre_remove() {\n  _deb_run_script remove %s\n}\n\n' "$b64" >> "$install_file"
    end

    if test -f "$control_dir/postrm"
        set -l b64 (command base64 -w 0 -- "$control_dir/postrm")
        printf 'post_remove() {\n  _deb_run_script remove %s\n}\n\n' "$b64" >> "$install_file"
    end

    command chmod 644 -- "$install_file"
end

function main
    umask 0022

    argparse \
        'h/help' \
        'o/output=' \
        'c/compression=' \
        'n/no-deps' \
        's/scripts' \
        'e/edit' \
        'i/install' \
        'k/keep-temp' \
        -- $argv
    or begin
        print_usage >&2
        return 2
    end

    if set -q _flag_help
        print_usage
        return 0
    end

    if test (count $argv) -ne 1
        log_err "Expected exactly one .deb input file."
        print_usage >&2
        return 2
    end

    set -l deb_input "$argv[1]"
    if not test -f "$deb_input"
        log_err "File not found: $deb_input"
        return 1
    end
    set -l deb_abs (command realpath -- "$deb_input")

    set -l comp zst
    if set -q _flag_compression
        set comp (string lower -- "$_flag_compression")
    end

    set -l pkg_ext
    set -l comp_cmd
    switch "$comp"
        case zst zstd
            set pkg_ext ".pkg.tar.zst"
            set comp_cmd zstd -c -T0 -
        case xz
            set pkg_ext ".pkg.tar.xz"
            set comp_cmd xz -c -T0 -
        case gz gzip
            set pkg_ext ".pkg.tar.gz"
            set comp_cmd gzip -c -f -n
        case none tar
            set pkg_ext ".pkg.tar"
            set comp_cmd cat
        case '*'
            log_err "Unsupported compression format '$comp'. Choose: zst, xz, gz, none."
            return 2
    end

    # Verify required tools exist.
    set -l req_tools bsdtar gzip find sort awk date realpath mktemp
    if test "$comp_cmd[1]" != cat
        set -a req_tools "$comp_cmd[1]"
    end
    if set -q _flag_scripts
        set -a req_tools base64
    end
    for tool in $req_tools
        if not type -q "$tool"
            log_err "Required command not found: $tool"
            return 1
        end
    end

    set -l workdir (command mktemp -d -t deb-to-arch.XXXXXX)
    or begin
        log_err "Failed to create temporary directory."
        return 1
    end

    set -l keep_temp 0
    if set -q _flag_keep_temp
        set keep_temp 1
    end

    # Ensure cleanup on interrupt or termination.
    set -g _deb_to_arch_workdir "$workdir"
    set -g _deb_to_arch_keep "$keep_temp"
    function _deb_to_arch_cleanup --on-signal INT --on-signal TERM
        if test "$_deb_to_arch_keep" -eq 0 -a -n "$_deb_to_arch_workdir" -a -d "$_deb_to_arch_workdir"
            command rm -rf -- "$_deb_to_arch_workdir"
        end
        exit 130
    end

    set -l deb_dir "$workdir/deb"
    set -l control_dir "$workdir/control"
    set -l pkg_dir "$workdir/pkg"
    command mkdir -p -- "$deb_dir" "$control_dir" "$pkg_dir"

    log_info "Extracting "(command basename -- "$deb_abs")"..."
    if not command bsdtar -xf "$deb_abs" -C "$deb_dir"
        log_err "Failed to extract .deb archive. Is '$deb_input' a valid Debian package?"
        test $keep_temp -eq 0; and command rm -rf -- "$workdir"
        return 1
    end

    set -l control_archive (command find "$deb_dir" -maxdepth 1 -type f -name 'control.tar*' | head -n 1)
    set -l data_archive (command find "$deb_dir" -maxdepth 1 -type f -name 'data.tar*' | head -n 1)

    if test -z "$control_archive" -o -z "$data_archive"
        log_err "Invalid .deb archive: missing control.tar.* or data.tar.*"
        test $keep_temp -eq 0; and command rm -rf -- "$workdir"
        return 1
    end

    if not command bsdtar -xf "$control_archive" -C "$control_dir"
        log_err "Failed to extract control archive."
        test $keep_temp -eq 0; and command rm -rf -- "$workdir"
        return 1
    end

    if not command bsdtar -xpf "$data_archive" -C "$pkg_dir"
        log_err "Failed to extract data archive."
        test $keep_temp -eq 0; and command rm -rf -- "$workdir"
        return 1
    end

    set -l control_file "$control_dir/control"
    if not test -f "$control_file"
        log_err "Missing 'control' metadata file inside $control_archive."
        test $keep_temp -eq 0; and command rm -rf -- "$workdir"
        return 1
    end

    # Parse Deb822 control file (first stanza).
    set -l deb_package ''
    set -l deb_version ''
    set -l deb_arch ''
    set -l deb_desc ''
    set -l deb_url ''
    set -l deb_maintainer ''
    set -l deb_depends ''
    set -l deb_pre_depends ''
    set -l current_field ''

    while read -l line
        if test -z "$line"
            break
        end

        if string match -qr '^[ \t]' -- "$line"
            set -l cont (string trim -- "$line")
            switch "$current_field"
                case depends
                    set deb_depends "$deb_depends $cont"
                case pre-depends
                    set deb_pre_depends "$deb_pre_depends $cont"
            end
            continue
        end

        if string match -qr '^([^:]+):(.*)$' -- "$line"
            set -l parts (string match -r '^([^:]+):(.*)$' -- "$line")
            set current_field (string lower -- (string trim -- "$parts[2]"))
            set -l val (string trim -- "$parts[3]")
            switch "$current_field"
                case package
                    set deb_package "$val"
                case version
                    set deb_version "$val"
                case architecture
                    set deb_arch "$val"
                case description
                    set deb_desc "$val"
                case homepage
                    set deb_url "$val"
                case maintainer
                    set deb_maintainer "$val"
                case depends
                    set deb_depends "$val"
                case pre-depends
                    set deb_pre_depends "$val"
            end
        end
    end < "$control_file"

    if test -z "$deb_package" -o -z "$deb_version"
        log_err "Control file is missing required Package or Version fields."
        test $keep_temp -eq 0; and command rm -rf -- "$workdir"
        return 1
    end

    set -l pkgname (normalize_pkgname "$deb_package")
    set -l pkgver (normalize_pkgver "$deb_version")
    set -l pkgarch (map_arch "$deb_arch")
    set -l pkgdesc "$deb_desc"
    if test -z "$pkgdesc"
        set pkgdesc "Converted from Debian package $deb_package"
    end
    set -l packager "$deb_maintainer"
    if test -z "$packager"
        set packager "deb-to-arch <unknown>"
    end

    log_info "Package: $pkgname $pkgver ($pkgarch)"

    # Normalize directory layout to prevent Arch usr-merge symlink conflicts.
    if not normalize_filesystem "$pkg_dir"
        log_err "Failed while normalizing filesystem layout."
        test $keep_temp -eq 0; and command rm -rf -- "$workdir"
        return 1
    end

    # Translate Debian dependencies to Arch package names.
    set -l arch_deps
    set -l unmapped_deps
    if not set -q _flag_no_deps
        set -l combined_deps "$deb_pre_depends"
        if test -n "$deb_depends"
            if test -n "$combined_deps"
                set combined_deps "$combined_deps, $deb_depends"
            else
                set combined_deps "$deb_depends"
            end
        end

        if test -n "$combined_deps"
            for item in (string split ',' -- "$combined_deps")
                set -l expr (string trim -- "$item")
                if test -z "$expr"
                    continue
                end
                set -l resolved (resolve_dep_expr "$expr")
                if test $status -eq 0 -a -n "$resolved"
                    if not contains -- "$resolved" $arch_deps
                        set -a arch_deps "$resolved"
                    end
                else
                    set -a unmapped_deps "$expr"
                end
            end
        end
    end

    if test (count $unmapped_deps) -gt 0
        log_warn "Skipped unmapped Debian dependencies (install Arch equivalents manually if needed):"
        for u in $unmapped_deps
            echo "    - $u" >&2
        end
    end

    # Detect Debian maintainer scripts.
    set -l found_scripts
    for s in preinst postinst prerm postrm
        if test -f "$control_dir/$s"
            set -a found_scripts "$s"
        end
    end

    if test (count $found_scripts) -gt 0
        if set -q _flag_scripts
            log_info "Wrapping Debian maintainer scripts into .INSTALL: "(string join ', ' -- $found_scripts)
            generate_install_script "$control_dir" "$pkg_dir/.INSTALL"
        else
            log_warn "Debian maintainer scripts ignored ("(string join ', ' -- $found_scripts)"). Re-run with --scripts to include them."
        end
    end

    # Collect backup files from Debian conffiles.
    set -l backup_files
    if test -f "$control_dir/conffiles"
        while read -l cf
            set -l rel (string replace -r '^/+' '' -- (string trim -- "$cf"))
            set rel (string replace -r '^(bin|sbin|usr/sbin)/' 'usr/bin/' -- "$rel")
            set rel (string replace -r '^(lib|lib64|usr/lib64)/' 'usr/lib/' -- "$rel")
            set rel (string replace -r '^var/run/' 'run/' -- "$rel")
            set rel (string replace -r '^var/lock/' 'run/lock/' -- "$rel")
            if test -n "$rel" -a -e "$pkg_dir/$rel"
                set -a backup_files "$rel"
            end
        end < "$control_dir/conffiles"
    end

    set -l builddate (command date -u +%s)
    set -l pkgsize (compute_installed_size "$pkg_dir")

    # Write .PKGINFO.
    set -l pkginfo_file "$pkg_dir/.PKGINFO"
    begin
        echo "# Generated by deb-to-arch.fish"
        echo "pkgname = $pkgname"
        echo "pkgbase = $pkgname"
        echo "xdata = pkgtype=pkg"
        echo "pkgver = $pkgver"
        echo "pkgdesc = $pkgdesc"
        if test -n "$deb_url"
            echo "url = $deb_url"
        end
        echo "builddate = $builddate"
        echo "packager = $packager"
        echo "size = $pkgsize"
        echo "arch = $pkgarch"
        echo "license = custom"
        for bf in $backup_files
            echo "backup = $bf"
        end
        for dep in $arch_deps
            echo "depend = $dep"
        end
    end > "$pkginfo_file"
    command chmod 644 -- "$pkginfo_file"

    if set -q _flag_edit
        set -l editor vi
        if set -q EDITOR; and test -n "$EDITOR"
            set editor $EDITOR
        end
        log_info "Opening .PKGINFO in $editor..."
        $editor "$pkginfo_file"
    end

    # Determine output file path.
    set -l default_name "$pkgname-$pkgver-$pkgarch$pkg_ext"
    set -l output_path "$PWD/$default_name"
    if set -q _flag_output
        if test -d "$_flag_output"
            set output_path (string replace -r '/+$' '' -- "$_flag_output")"/$default_name"
        else
            set output_path "$_flag_output"
        end
    end
    set -l output_dir (command dirname -- "$output_path")
    command mkdir -p -- "$output_dir"
    set output_path (command realpath -m -- "$output_path")

    # Generate .MTREE and package archive from inside $pkg_dir.
    set -l orig_pwd "$PWD"
    cd "$pkg_dir"; or begin
        log_err "Failed to enter staging directory."
        test $keep_temp -eq 0; and command rm -rf -- "$workdir"
        return 1
    end

    log_info "Generating .MTREE..."
    command find . -mindepth 1 -printf '%P\0' \
        | LC_ALL=C command sort -z \
        | LANG=C command bsdtar -cnf - --format=mtree \
            --options='!all,use-set,type,uid,gid,mode,time,size,sha256,link' \
            --uid 0 --gid 0 --uname root --gname root \
            --null --files-from - --exclude .MTREE \
        | command gzip -c -f -n > .MTREE
    if not check_pipestatus $pipestatus
        cd "$orig_pwd"
        log_err "Failed to generate .MTREE."
        test $keep_temp -eq 0; and command rm -rf -- "$workdir"
        return 1
    end
    command chmod 644 -- .MTREE

    log_info "Creating Arch package: $output_path"
    command find . -mindepth 1 -printf '%P\0' \
        | LC_ALL=C command sort -z \
        | LANG=C command bsdtar --no-fflags --no-read-sparse -cnf - \
            --uid 0 --gid 0 --uname root --gname root \
            --null --files-from - \
        | command $comp_cmd > "$output_path"
    if not check_pipestatus $pipestatus
        cd "$orig_pwd"
        command rm -f -- "$output_path"
        log_err "Failed to build Arch package archive."
        test $keep_temp -eq 0; and command rm -rf -- "$workdir"
        return 1
    end

    cd "$orig_pwd"

    if test $keep_temp -eq 1
        log_info "Kept temporary directory: $workdir"
    else
        command rm -rf -- "$workdir"
    end

    log_info "Done! Install with:"
    echo "    sudo pacman -U '$output_path'"

    if set -q _flag_install
        log_info "Installing package with pacman..."
        command sudo pacman -U -- "$output_path"
        return $status
    end

    return 0
end

main $argv
exit $status
