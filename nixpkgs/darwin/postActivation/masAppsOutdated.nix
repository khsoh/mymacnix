{
  config,
  pkgs,
  lib,
  ...
}:
let
  idNameMap = builtins.attrValues (
    builtins.mapAttrs (name: id: "${toString id}|${name}") (
      config.homebrew.masApps // config.programs.mas.packages
    )
  );
  idNameMapStr = builtins.concatStringsSep "\n" idNameMap;
in
{
  system.activationScripts.preActivation.text =
    lib.mkIf config.programs.mas.enable
      # bash
      ''
        # shellcheck disable=SC2059
        printf "''${GREEN}''${BOLD}======== Detecting for MAS app upgrades ========''${ESC}\n"

        MAS=${pkgs.mas}/bin/mas
        TARGET_FILE="/tmp/masapps_upgrades"
        : > "$TARGET_FILE"
        chown ${config.system.primaryUser} "$TARGET_FILE"

        OUTDATED_IDS=$(sudo -i -u ${config.system.primaryUser} $MAS outdated | awk '{print $1}')

        echo "${idNameMapStr}" | while IFS="|" read -r MAP_ID MAP_NAME; do
          for ID in $OUTDATED_IDS; do
            if [ "$ID" == "$MAP_ID" ]; then
              ENTRY="\"$MAP_NAME\"=$MAP_ID"
              echo "$ENTRY" >> "$TARGET_FILE"
              echo "Homebrew mas app update: $ENTRY"
            fi
          done
        done

        echo ""
        sleep 10
      '';
}
