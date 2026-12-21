_: {
  flake.modules.nixos.router =
    { config, private, ... }:
    let
      lan = "lan0";
      wan = "wlo1";
    in
    {
      imports = [ private.router ];

      assertions = [
        {
          assertion =
            config.networking.interfaces ? ${lan}
            && config.networking.firewall.interfaces ? ${lan}
            && config.services.keepalived.vrrpInstances.lan.virtualIps != [ ]
            && config.services.dnsmasq.settings ? dhcp-range;
          message = "HOMELAB lacks the ${lan} address, its firewall ports, the gateway address or the dhcp range";
        }
      ];

      homelab.healthUnits = [
        "dnsmasq"
        "keepalived"
      ];

      systemd.network.links."10-lan" = {
        matchConfig.Driver = "igc"; # a bios update renumbered the pci path
        linkConfig.Name = lan;
      };

      networking.networkmanager.unmanaged = [ lan ];

      networking.nat = {
        enable = true;
        internalInterfaces = [ lan ];
        externalInterface = wan;
      };

      services.chrony.enable = true;

      services.keepalived = {
        enable = true;
        vrrpInstances.lan = {
          interface = lan;
          virtualRouterId = 77;
          trackInterfaces = [ wan ];
        };
      };

      services.dnsmasq = {
        enable = true;
        resolveLocalQueries = false;
        settings = {
          interface = lan;
          bind-dynamic = true;
        };
      };
    };
}
