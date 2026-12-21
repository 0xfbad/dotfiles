_: {
  flake.modules.nixos.serverRollback =
    { config, lib, ... }:
    let
      tries = config.boot.lanzaboote.bootCounting.initialTries;

      rebootWhileCounting = ''
        var=/sys/firmware/efi/efivars/LoaderBootCountPath-4a67b082-0a4c-41cf-b6c7-440b29bb8c4f

        [ -e "$var" ] || exit 0

        tried=$(tr -d '\0' < "$var")
        tried=''${tried##*-}
        tried=''${tried%.efi}

        [ "$tried" -le ${toString tries} ] || exit 0 # systemd-boot still counts attempts on entries marked bad

        systemctl reboot --force
      '';
    in
    {
      options.homelab.healthUnits = lib.mkOption {
        type = lib.types.listOf lib.types.str;
      };

      config = {
        homelab.healthUnits = lib.mkBefore [ "sshd" ];

        boot.kernelParams = [ "panic=30" ];

        boot.initrd.systemd.services.boot-deadline = {
          wantedBy = [ "initrd.target" ];
          unitConfig.DefaultDependencies = false;
          script = ''
            sleep 300

            ${rebootWhileCounting}
          '';
        };

        systemd.services.boot-deadline = {
          wantedBy = [ "sysinit.target" ];
          unitConfig.DefaultDependencies = false;
          restartIfChanged = false;
          serviceConfig.RemainAfterExit = true;
          script = ''
            sleep 300

            systemctl is-active --quiet systemd-bless-boot && exit 0

            ${rebootWhileCounting}
          '';
        };

        systemd.services.boot-health = {
          requiredBy = [ "boot-complete.target" ];
          before = [ "boot-complete.target" ];
          restartIfChanged = false;
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
          };
          script = ''
            healthy() {
              local unit

              for unit in ${toString config.homelab.healthUnits}; do
                systemctl is-active --quiet "$unit" || return 1
              done
            }

            until healthy; do
              [ "$SECONDS" -lt 240 ] || exit 1

              sleep 5
            done
          '';
        };
      };
    };
}
