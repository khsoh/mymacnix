{
  config,
  pkgs,
  lib,
  ...
}:
let
  overlayInfo = pkgs.overlaidNixpkgsInfo or { }; # name -> { revision; version; url; path; label; }
  overlaidNames = builtins.attrNames overlayInfo;

  # store paths of every output of a derivation
  outPaths = p: map (o: p.${o}.outPath) (p.outputs or [ "out" ]);
in
{
  system.activationScripts.postActivation.text = lib.mkIf (overlaidNames != [ ]) (
    lib.mkAfter (
      # bash
      ''
        # shellcheck disable=SC2059
        printf "''${GREEN}''${BOLD}======== Checking overlaid nixpkgs whether these may be removed ========''${ESC}\n"

        LATESTREV=$(curl -sIL --connect-timeout 20 \
          --retry 3 \
          --retry-delay 10 \
          --retry-connrefused \
          -o /dev/null -w '%{url_effective}' "$(nix-channel --list | awk '/^nixpkgs / { print $2 }')" | sed -e 's/.*[\./]//')
        LATESTREV="''${LATESTREV:0:12}"

        # Resolved at runtime: the toplevel cannot be referenced from inside
        # the activation script (it would be an eval-time cycle).
        SYSTEM=$(readlink -f /nix/var/nix/profiles/system 2>/dev/null || true)
        CLOSURE=""
        if [ -n "$SYSTEM" ] && [ -d "$SYSTEM" ]; then
          CLOSURE=$(${pkgs.nix}/bin/nix-store -qR "$SYSTEM" 2>/dev/null || true)
        fi
        in_closure() { printf '%s\n' "$CLOSURE" | grep -qxF -- "$1"; }
      ''
      + (builtins.concatStringsSep "\n" (
        map (
          name:
          let
            pkg = pkgs.${name};
            info = overlayInfo.${name};
            commits = pkg.ignoredCommits or [ ];
            paths = outPaths pkg;

            # any of the package's outputs present in the closure
            closureCheck = ''
              if printf '%s\n' "$CLOSURE" | grep -qxF ${lib.concatMapStringsSep " " (p: "-e '${p}'") paths}; then
                USED=true
              fi
            '';

            # only emit the comparison loop if there is something to compare against
            commitCheck = lib.optionalString (commits != [ ]) ''
              case "$LATESTREV" in
                ${lib.concatStringsSep "|" (map (c: "'${c}'") commits)})
                  FOUND=true
                  ;;
              esac
            '';
          in
          # bash
          ''
            # shellcheck disable=SC2059
            printf "''${BLUE}''${BOLD}==>''${ESC} Overlaid package ${pkg.name} with label ${info.label} and commit ${info.revision} (ignored: ${lib.concatStringsSep " " commits})\n"

            # if the closure could not be determined, don't claim the package is unused
            USED=true
            if [ -n "$CLOSURE" ]; then
              USED=false
              ${closureCheck}
            else
              # shellcheck disable=SC2059
              printf "''${RED}''${BOLD}===>''${ESC}  could not read the system closure; skipping usage check\n"
            fi

            if [ "$USED" = false ]; then
              # shellcheck disable=SC2059
              printf "''${RED}''${BOLD}===>''${ESC}  not in the runtime closure of the system (build-time input only, or not used)\n"
            else
              FOUND=false
              ${commitCheck}

              if [ "$FOUND" = false ]; then
                # shellcheck disable=SC2059
                printf "''${RED}''${BOLD}======== ${pkg.name} NOT YET tested with latest nixpkgs ($LATESTREV) without the overlay ========''${ESC}\n"
                # shellcheck disable=SC2059
                printf "''${RED}''${BOLD}===>''${ESC} Consider removing the overlay for the package and testing package with latest nixpkgs revision.\n"
              fi
            fi
          ''
        ) overlaidNames
      ))
      + ''
        echo ""
      ''
    )
  );
}
