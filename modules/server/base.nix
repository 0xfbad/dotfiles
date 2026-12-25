_: {
  flake.modules.nixos.serverBase =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      assertions = [
        {
          assertion = config.users.users.fbad.openssh.authorizedKeys.keys != [ ];
          message = "HOMELAB lacks ssh keys for fbad";
        }
      ];

      boot.loader.efi.canTouchEfiVariables = true;
      boot.loader.systemd-boot.editor = false;
      boot.kernelPackages = pkgs.linuxPackages_latest;

      fileSystems."/".fsType = "ext4";
      fileSystems."/boot" = {
        fsType = "vfat";
        options = [
          "fmask=0077"
          "dmask=0077"
        ];
      };

      networking.networkmanager.enable = true;
      networking.networkmanager.wifi.powersave = false;

      boot.extraModprobeConfig = ''
        options iwlmvm power_scheme=1
      '';
      boot.kernelParams = [
        "pcie_aspm.policy=performance"
        "split_lock_detect=off" # kernel 7.2 panics on skb split locks even in warn mode
      ];
      powerManagement.cpuFreqGovernor = "performance";

      services.openssh = {
        enable = true;
        settings = {
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
        };
      };

      services.beszel.agent = {
        enable = true;
        openFirewall = false;
        environment = {
          LISTEN = "127.0.0.1:45876";
          DOCKER_HOST = "";
          SKIP_SYSTEMD_LOGS = true;
        };
      };
      systemd.services.beszel-agent.serviceConfig.SupplementaryGroups = lib.mkForce [ ];

      programs.nh.enable = true;

      users.users.fbad.uid = 1000;

      environment.systemPackages = with pkgs; [
        atop
        pciutils
        usbutils
      ];
    };
}
