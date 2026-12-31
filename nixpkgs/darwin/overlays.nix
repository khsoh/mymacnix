let
  # 1. Define pinned sources there
  # You can have different URLs/commits for different packages
  # You can comment out everything within sources if there is nothing to override
  sources = {
    # "bitwarden-desktop" = {
    #   # url = "https://github.com/NixOS/nixpkgs/archive/05988b07fb05.tar.gz"; # GOOD
    #   url = <nixpkgs>; # Use the latest version - will add in permittedInsecurePackages attribute
    #   ignoredCommits = [
    #     "6d12004108e0"
    #     "335f0738cb2f"
    #   ];
    #   # Optional: Add a description or version tag for clarity
    #   desc = "Modified bitwarden-desktop to support EOL electron";
    #   # Override with EOL electron version
    #   permittedInsecurePackages = [ "electron-39.8.10" ];
    # };
    # "audacity" = {
    #   url = "https://github.com/NixOS/nixpkgs/archive/f20cd90e28fe.tar.gz"; # GOOD
    #   # url = <nixpkgs>; # Use the latest version - will add in permittedInsecurePackages attribute
    #   ignoredCommits = [
    #     "7a6522c86871"
    #     "f3a77a0c9b18"
    #     "682ba80136e2"
    #     "e513db7b0a65"
    #     "5adc50831c25"
    #   ];
    #   # Optional: Add a description or version tag for clarity
    #   desc = "Used older audacity";
    # };
    # "neovide" = {
    #   url = "https://github.com/NixOS/nixpkgs/archive/13e53762c5af.tar.gz"; # GOOD
    #   # url = <nixpkgs>; # Use the latest version - will add in permittedInsecurePackages attribute
    #   ignoredCommits = [
    #     "6dadaf4375be"
    #   ];
    #   # Optional: Add a description or version tag for clarity
    #   desc = "Used older neovide";
    # };
    "gfxstream" = {
      url = <nixpkgs>;
      ignoredCommits = [
        "2996381a2e5e"
        "c844c7349079"
        "6c59ec34264d"
        "060cb18a61fd"
        "f4b8fa8a823e"
      ];
      postPatch = ''
        substituteInPlace host/gl/glestranslator/EGL/MacNative.m \
          --replace-fail 'IOSurfaceRef* surface = (IOSurfaceRef*)iosurface;' 'IOSurfaceRef surface = (IOSurfaceRef)iosurface;'
      '';
    };
  };

  # Pull a commit hash out of a GitHub /archive/<sha>.tar.gz URL, if there is one
  commitFromUrl =
    url:
    let
      m = builtins.match ".*/archive/([0-9a-f]+)(\\.tar\\.gz)?" url;
    in
    if m == null then null else builtins.head m;

  # 2. Helper function to create the override logic for a single package
  # This takes the package name, the source config, and the original package
  mkOverride =
    pkgName: srcConfig: prev:
    let
      # Filter out 'rewriteURL' if it is null to stop nixpkgs from crashing
      baseConfig =
        if prev.config ? rewriteURL && prev.config.rewriteURL == null then
          removeAttrs prev.config [ "rewriteURL" ]
        else
          prev.config;

      # Inject the local package exceptions into the config block if they exist
      safeConfig =
        baseConfig
        // (
          if srcConfig ? permittedInsecurePackages then
            {
              permittedInsecurePackages =
                (baseConfig.permittedInsecurePackages or [ ]) ++ srcConfig.permittedInsecurePackages;
            }
          else
            { }
        );

      nixpkgsSource =
        if builtins.isPath srcConfig.url then srcConfig.url else fetchTarball { url = srcConfig.url; };

      # Import the pinned version for this specific source
      # Pass prev.config to the imported nixpkgs instance to respect
      # any package that enable allowUnfreePredicate.
      pinnedPkgs = import nixpkgsSource {
        # inherit (prev) config;
        config = safeConfig;
        system = prev.stdenv.hostPlatform.system;
      };
      pinnedPkg = pinnedPkgs.${pkgName};

      # Get the original package from the current channel (prev)
      originalPkg = prev.${pkgName};

      # --- NEW: describe the nixpkgs this package is actually built from ---
      pinnedLib = pinnedPkgs.lib;
      urlCommit = if builtins.isString srcConfig.url then commitFromUrl srcConfig.url else null;
      revision =
        let
          fromLib =
            if pinnedLib.trivial ? revisionWithDefault then
              pinnedLib.trivial.revisionWithDefault null
            else
              null;
        in
        if fromLib != null then
          fromLib
        else if urlCommit != null then
          urlCommit
        else
          "unknown";

      nixpkgsInfo = {
        inherit revision;
        version = pinnedLib.version;
        # what you put in the sources attrset (URL or <nixpkgs> store path)
        url = toString srcConfig.url;
        # the store path of the nixpkgs tree that was imported
        path = toString nixpkgsSource;
        # convenient one-liner for logs / activation scripts
        label =
          if builtins.isPath srcConfig.url then
            "nixpkgs ${pinnedLib.version} (${toString nixpkgsSource})"
          else
            "nixpkgs ${pinnedLib.version} @ ${srcConfig.url}";
      };
    in
    # Apply the override
    pinnedPkg.overrideAttrs (old: {
      passthru =
        (originalPkg.passthru or { })
        // (old.passthru or { })
        // {
          ignoredCommits = srcConfig.ignoredCommits;
          nixpkgs = nixpkgsInfo;
        };
      postPatch = (old.postPatch or "") + (srcConfig.postPatch or "");
    });

  # 3. Construct the final overlay function
  # We iterate over our sources map and build the attribute set
  overlayFn =
    final: prev:
    let
      overlaid = builtins.listToAttrs (
        map (pkgName: {
          name = pkgName;
          value = mkOverride pkgName sources.${pkgName} prev;
        }) (builtins.attrNames sources)
      );
    in
    overlaid
    // {
      # Optional convenience: pkgName -> nixpkgs info, so the activation
      # script can iterate without hard-coding package names.
      overlaidNixpkgsInfo = builtins.mapAttrs (_: pkg: pkg.passthru.nixpkgs) overlaid;
    };
in
[ overlayFn ]
