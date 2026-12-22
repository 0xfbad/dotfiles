{ inputs, ... }: {
  flake.modules.nixos.serverT3code =
    { lib, pkgs, ... }:
    let
      agents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};

      agy = pkgs.writeShellApplication {
        name = "agy";
        text = ''
          # only the acp subcommand defines --disable-telemetry
          if [ "''${1-}" = acp ]; then
            shift
            exec ${lib.getExe agents.antigravity-cli} acp --disable-telemetry "$@"
          fi

          exec ${lib.getExe agents.antigravity-cli} "$@"
        '';
      };
    in
    {
      users.users.fbad.linger = true;

      home-manager.users.fbad = {
        programs.t3code = {
          enable = true;
          package = import ../_t3code.nix {
            inherit inputs pkgs;
            providerPackages = [
              agy
              agents.claude-code
              pkgs.codex
              pkgs.gh
              pkgs.git
            ];
          };

          server = {
            enable = true;
            extraArgs = [
              "--host"
              "127.0.0.1"
              "--port"
              "3773"
            ];
          };

          userSettings = {
            enableProviderUpdateChecks = false;
            providerInstances.antigravity = {
              driver = "antigravity";
              enabled = true;
            };
          };
        };

        systemd.user.services.t3code.Service = {
          EnvironmentFile = "-%E/t3code/claude.env"; # holds CLAUDE_CODE_OAUTH_TOKEN
          Environment = [
            "DISABLE_ERROR_REPORTING=1"
            "DISABLE_TELEMETRY=1"
          ];

          OOMPolicy = "continue"; # one killed agent would stop t3
        };

        programs.codex = {
          enable = true;
          package = null;
          mutableSettings = true; # t3 also writes config.toml

          settings = {
            analytics.enabled = false;
            feedback.enabled = false;
          };
        };
      };
    };
}
