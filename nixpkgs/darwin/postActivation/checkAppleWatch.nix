{
  config,
  lib,
  userInfo,
  ...
}:
{
  system.activationScripts.postActivation.text =
    lib.mkIf
      (
        config.security.pam.services.sudo_local.enable
        && config.security.pam.services.sudo_local.watchIdAuth
      )
      (
        lib.mkAfter
          # bash
          ''
            # shellcheck disable=SC2059
            printf "''${GREEN}''${BOLD}======== Checking Apple Watch Auto Unlock status ========''${ESC}\n"

            PLIST="${userInfo.home}/Library/Sharing/AutoUnlock/pairing-records.plist"

            if [[ -f "$PLIST" ]] && [[ "$(plutil -convert json -o - "$PLIST" 2>/dev/null)" != "{}" ]]; then
              # shellcheck disable=SC2059
              printf "''${BLUE}''${BOLD}Apple Watch Auto Unlock is ENABLED''${ESC}\n"
            else
              # shellcheck disable=SC2059
              printf "''${RED}''${BOLD}Apple Watch Auto Unlock is DISABLED - must be ENABLED to unlock apps with Apple Watch''${ESC}\n"
            fi

            # shellcheck disable=SC2059
            printf "''${BLUE}''${BOLD}==>''${ESC} Completed checking Appled Watch Auto Unlock status\n"

            echo ""
          ''
      );
}
