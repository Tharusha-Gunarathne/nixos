{...}: {
  flake.nixosModules.nixLd = {pkgs, ...}: {
    # Shared dynamic libraries for unpatched/foreign binaries and uv-managed
    # Python runtimes. Nix-built Python/uv binaries that dlopen manylinux wheels
    # receive these libraries via targeted wrappers in dev/python.nix and
    # dev/development.nix instead of polluting global LD_LIBRARY_PATH.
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
      ];
    };
  };
}
