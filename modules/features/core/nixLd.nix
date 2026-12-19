{...}: {
  flake.nixosModules.nixLd = {pkgs, ...}: {
    # Shared dynamic libraries for unpatched/foreign binaries, uv-managed
    # Python runtimes, IDE language servers, and native wheels/addons.
    # NIX_LD_LIBRARY_PATH only applies to foreign ELF binaries, keeping
    # Nix-built desktop applications isolated from global LD_LIBRARY_PATH.
    programs.nix-ld = {
      enable = true;
      libraries = with pkgs; [
        stdenv.cc.cc.lib
        zlib
        openssl
        curl
        libffi
        ncurses
        bzip2
        sqlite
        xz
        expat
        zstd
        glib
        libGL
        fontconfig
        freetype
        libxml2
        libxslt
        libpq
        icu
        libxcrypt-legacy
        util-linux
        dbus
        wayland
        libxkbcommon
        fuse
        fuse3
        libx11
        libxcb
        libxext
        libxrender
        libsm
        libice
      ];
    };
  };
}
