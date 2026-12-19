{
  description = "Pinned external source registry";

  outputs = _: {
    sourcePins = {
      modernz = {
        owner = "Samillion";
        repo = "ModernZ";
        rev = "ee54d5836c5618d0eae6458f7897fce415721d50";
        hash = "sha256-xHiKE84qBYa8wnLMhrTnOZPLwdY7ddW7ayIfFz1dIRw=";
      };

      spicetify-comfy = {
        owner = "Comfy-Themes";
        repo = "Spicetify";
        rev = "32ff101e27cfd33d85b7cc587f7f95db6b2df8b0";
        hash = "sha256-sqvmSXJMLE2in/cB8ZIJE/t4J5D0PKRddWECdYJjgX0=";
      };

      spicetify-marketplace = {
        owner = "spicetify";
        repo = "spicetify-marketplace";
        rev = "6e9d55950e8ebe80799dec2df0a4504df3c6c6d5";
        hash = "sha256-Qf6jK4lR/A2/LHrXywz/agZn4sDROhY3EwxLRmUeLCY=";
      };

      mpv-scripts-eisa01 = {
        owner = "Eisa01";
        repo = "mpv-scripts";
        rev = "b9e63743a858766c9cc7a801d77313b0cecdb049";
        hash = "sha256-XuFvCBOIiLncgsDZJJjU/qSSJJ5SfNF16pIJjIWUJ+A=";
      };

      # pam_fprintd fork that prompts for the password while listening on
      # the fingerprint reader (fingerprint.nix, sudo only). Audited at
      # this commit: a match returns success; a typed password is only
      # stored as PAM_AUTHTOK for pam_unix to check.
      fprintGrosshack = {
        domain = "gitlab.com";
        owner = "mishakmak";
        repo = "pam-fprint-grosshack";
        rev = "45b42524fb5783e1e555067743d7e0f70d27888a"; # grosshack branch, 1.94.2
        hash = "sha256-obczZbf/oH4xGaVvp3y3ZyDdYhZnxlCWvL0irgEYIi0=";
      };

      kdeconnectPortalFix = {
        owner = "iamnarayana";
        repo = "wayland-kdeconnect-fix";
        rev = "ea55f66c8238235983d60d381bf2abe1fed50043";
        hash = "sha256-OW18+pO92XvlTLrHo+S9/EVUophr5Dl1GdGJcmVAq/o=";
      };

      nothingKdeTheme = {
        owner = "Contraill";
        repo = "Nothing-Kde-Theme";
        rev = "156f19ab9f4e499d341475bbf891985e0d5d865a";
        hash = "sha256-6fSKOXwqPY6RD6helHJ1NlmYlOKFMTXHLsmOAWz6h7E=";
      };
    };

    releaseAssets = {
      lotion = {
        version = "1.5.0";
        url = "https://github.com/puneetsl/lotion/releases/download/v1.5.0/lotion_1.5.0_amd64.deb";
        sha256 = "031bgqfgnxwc00pir8ipjpfkxc5g50739h104fzhsqanza02sag8";
      };

      xdm = {
        version = "8.0.29";
        url = "https://github.com/subhra74/xdm/releases/download/8.0.29/xdman_gtk_8.0.29_amd64.deb";
        sha256 = "04cydd5i94qbnsi2535mswapng6hbwc567jhzbq8s715n0nvnn9n";
      };
    };
  };
}
