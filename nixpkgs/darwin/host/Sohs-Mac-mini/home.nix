{
  config,
  osConfig,
  pkgs,
  lib,
  user,
  ...
}:
let
  # Helper for supporting glasp/clasp type definitions for Google Apps Script
  gasTypes = pkgs.fetchzip {
    url = "https://registry.npmjs.org/@types/google-apps-script/-/google-apps-script-2.0.18.tgz";
    # Replace with actual sha256 on first build (Nix will print the expected hash)
    # sha256 = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
    sha256 = "sha256-0FDiDDmvahunVACvbB1tiqA13dPJK/09VGkaBchA0B0=";

  };
in
builtins.seq [ config osConfig pkgs user lib ] {
  # Places the extracted @types/google-apps-script folder cleanly into ~/.local/share/types
  home.file.".local/share/types/google-apps-script" = {
    source = gasTypes;
    recursive = true;
  };
}
