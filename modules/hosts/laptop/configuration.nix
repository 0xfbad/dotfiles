{ self, inputs, ... }: {
  flake.modules.nixos.laptopConfiguration =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    {
      imports = [
        inputs.windows-vm-stealth.nixosModules.default
        self.modules.nixos.laptopHardware
        self.modules.nixos.lanzaboote
        self.modules.nixos.workstation
        self.modules.nixos.niri-ar-desktop
      ];

      networking.hostName = "laptop";

      environment.etc = {
        "t3code/policy.json".text = builtins.toJSON {
          schemaVersion = 1;
          organization = "Personal";
          limits.telemetry = false;
        };
      }
      //
        lib.genAttrs
          (map (remote: "fwupd/remotes.d/${remote}.conf") [
            "lvfs"
            "lvfs-embargo"
            "lvfs-testing"
          ])
          (file: {
            source = lib.mkForce (
              pkgs.runCommand (baseNameOf file) { } ''
                sed 's/^ReportURI=.*/ReportURI=/' "${config.services.fwupd.package}/etc/${file}" > "$out"
              ''
            );
          });

      services.openssh = {
        enable = false;
        settings = {
          AuthenticationMethods = "publickey";
          PubkeyAuthentication = true;
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
        };
      };

      networking.firewall.extraInputRules = ''
        iifname "wt0" tcp dport 3773 accept
      '';

      networking.nftables.tables.netbird-peers = {
        family = "inet";
        content = ''
          set allowed {
            type ipv4_addr
          }

          chain prerouting {
            type filter hook prerouting priority filter; policy accept; # netbird heads every input chain with an accept for wt0

            iifname "wt0" tcp dport 3773 ip saddr != @allowed counter drop
          }
        '';
      };

      services.windows-vm-stealth = {
        enable = true;
        users = [ "fbad" ];
      };

      system.stateVersion = "24.11";

      services.upower = {
        enable = true;
        # HybridSleep still drains
        criticalPowerAction = "Hibernate";
        percentageLow = 15;
        percentageCritical = 5;
        percentageAction = 3;
      };

      # when the monitors sleep logind stops seeing the dock and suspends on the closed lid
      services.logind.settings.Login.HandleLidSwitchExternalPower = "ignore";

      services.power-profiles-daemon.enable = true;
      services.thermald.enable = true;
      services.fwupd.enable = true;
      hardware.nvidia.dynamicBoost.enable = true;
      # resume dies without it
      hardware.nvidia.powerManagement.enable = true;

      services.smartd = {
        enable = true;
        notifications.systembus-notify.enable = true;
      };

      # ppd never switches profiles on its own
      services.udev.extraRules = ''
        # usb pd ports are power_supply devices too
        SUBSYSTEM=="power_supply", ATTR{type}=="Mains", ATTR{online}=="0", TAG+="systemd", ENV{SYSTEMD_WANTS}+="power-profile-battery.service"
        # RUN would fire at coldplug before ppd is up
        SUBSYSTEM=="power_supply", ATTR{type}=="Mains", ATTR{online}=="1", TAG+="systemd", ENV{SYSTEMD_WANTS}+="power-profile-ac.service"
      '';
      systemd.services =
        let
          onPowerChange = description: script: {
            inherit description script;
            requires = [ "power-profiles-daemon.service" ];
            after = [ "power-profiles-daemon.service" ];
            path = [ pkgs.power-profiles-daemon ];
            serviceConfig = {
              Type = "oneshot";
              RuntimeDirectory = "power-profile";
              RuntimeDirectoryPreserve = true;
            };
          };
        in
        {
          netbird.environment.NB_METRICS_PUSH_ENABLED = "false";

          netbird-peers = {
            wantedBy = [ "multi-user.target" ];
            after = [ "nftables.service" ];
            partOf = [ "nftables.service" ];
            restartTriggers = config.systemd.services.nftables.serviceConfig.ExecStart; # a ruleset reload empties the sets

            path = [
              (import ../../_secret.nix pkgs)
              pkgs.nftables
            ];
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              User = "fbad";
              AmbientCapabilities = [ "CAP_NET_ADMIN" ];
            };
            script = ''
              peers=$(secret HOMELAB netbird peers)

              nft add element inet netbird-peers allowed "{ $peers }"
            '';
          };

          power-profile-battery = onPowerChange "Drop to power-saver on battery" ''
            current=$(powerprofilesctl get)
            if [ "$current" = power-saver ]; then exit 0; fi

            echo "$current" > "$RUNTIME_DIRECTORY/previous"
            powerprofilesctl set power-saver
          '';
          power-profile-ac = onPowerChange "Restore the power profile on ac" ''
            if [ "$(powerprofilesctl get)" != power-saver ]; then exit 0; fi

            previous=$(cat "$RUNTIME_DIRECTORY/previous" 2>/dev/null || echo balanced)
            rm -f "$RUNTIME_DIRECTORY/previous"
            powerprofilesctl set "$previous"
          '';
        };

      hardware.graphics.extraPackages = with pkgs; [
        intel-media-driver
        vpl-gpu-rt
        intel-compute-runtime
      ];
      # nvidia.nix pins this globally and nvidia-vaapi-driver only decodes
      environment.sessionVariables.LIBVA_DRIVER_NAME = lib.mkForce "iHD";

      home-manager.users.fbad.programs.niri.settings = {
        # externals skip the igpu to dgpu copy
        debug.render-drm-device = "/dev/dri/by-path/pci-0000:01:00.0-render";
        outputs."LG Electronics LG ULTRAGEAR+ 301NTMX55883" = {
          mode = {
            width = 2560;
            height = 1440;
            refresh = 239.970;
          };
          scale = 1.0;
          transform.rotation = 90;
          position = {
            x = -1440;
            y = -560;
          };
        };
        outputs."LG Electronics LG ULTRAGEAR+ 407NTWG1S097" = {
          mode = {
            width = 3440;
            height = 1440;
            refresh = 240.085;
          };
          scale = 1.0;
          position = {
            x = 0;
            y = 0;
          };
        };
      };

      boot.loader.efi.canTouchEfiVariables = true;
      boot.loader.timeout = 0;
      # dell ucsi errors spam the greeter tty
      boot.consoleLogLevel = 3;
    };
}
