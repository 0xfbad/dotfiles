_: {
  flake.modules.nixos.anonymity = { pkgs, ... }: {
    services.tor = {
      enable = true;
      client.enable = true;
      torsocks.enable = true;
    };

    services.dnscrypt-proxy = {
      enable = true;
      settings = {
        listen_addresses = [
          "127.0.0.1:53"
          "[::1]:53"
          # docker strips loopback nameservers
          "172.17.0.1:53"
        ];

        # the default includes google
        bootstrap_resolvers = [ "9.9.9.9:53" ];
        # dns is down until the probe passes, the default waits 60s offline
        netprobe_timeout = 10;

        dnscrypt_servers = true;
        # anonymized dns is dnscrypt only
        doh_servers = false;
        anonymized_dns = {
          skip_incompatible = true;
          routes = [
            {
              server_name = "*";
              # unrelated operators
              via = [
                "anon-cs-de"
                "anon-kama"
                "anon-dnswarden-swiss"
              ];
            }
          ];
        };
        require_dnssec = true;

        # agy analytics and updater
        blocked_names.blocked_names_file = pkgs.writeText "blocked-names.txt" ''
          =play.googleapis.com
          =antigravity-cli-auto-updater-974169037036.us-central1.run.app
        '';

        # sources replaces the whole default table
        sources = {
          public-resolvers = {
            urls = [
              "https://raw.githubusercontent.com/DNSCrypt/dnscrypt-resolvers/master/v3/public-resolvers.md"
              "https://download.dnscrypt.info/resolvers-list/v3/public-resolvers.md"
              "https://cdn.jsdelivr.net/gh/DNSCrypt/dnscrypt-resolvers@master/v3/public-resolvers.md"
            ];
            # a relative path resolves into /nix/store and refetches every start
            cache_file = "/var/cache/dnscrypt-proxy/public-resolvers.md";
            minisign_key = "RWQf6LRCGA9i53mlYecO4IzT51TGPpvWucNSCh1CBM0QTaLn73Y7GFO3";
            refresh_delay = 73;
            prefix = "";
          };

          relays = {
            urls = [
              "https://raw.githubusercontent.com/DNSCrypt/dnscrypt-resolvers/master/v3/relays.md"
              "https://download.dnscrypt.info/resolvers-list/v3/relays.md"
              "https://cdn.jsdelivr.net/gh/DNSCrypt/dnscrypt-resolvers@master/v3/relays.md"
            ];
            cache_file = "/var/cache/dnscrypt-proxy/relays.md";
            minisign_key = "RWQf6LRCGA9i53mlYecO4IzT51TGPpvWucNSCh1CBM0QTaLn73Y7GFO3";
            refresh_delay = 73;
            prefix = "";
          };
        };
      };
    };

    services.resolved = {
      enable = true;
      settings.Resolve = {
        # displaces the builtin cloudflare, google and quad9 fallbacks
        FallbackDNS = [
          "127.0.0.1"
          "::1"
        ];
        LLMNR = false;
        MulticastDNS = false;
      };
    };
  };
}
