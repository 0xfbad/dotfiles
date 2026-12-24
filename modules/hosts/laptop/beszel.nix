_: {
  flake.modules.nixos.laptopConfiguration =
    { lib, pkgs, ... }:
    let
      hub = "${pkgs.beszel}/bin/beszel-hub";

      secret = import ../../_secret.nix pkgs;

      tunnel = pkgs.writeShellApplication {
        name = "beszel-tunnel";
        runtimeInputs = [
          secret
          pkgs.openssh
        ];
        text = ''
          address=$(secret HOMELAB wan "$1")

          exec ssh -F /dev/null -NT \
            -o BatchMode=yes -o StrictHostKeyChecking=yes -o IdentitiesOnly=yes -o IdentityAgent=none \
            -o ExitOnForwardFailure=yes -o ConnectTimeout=10 -o ServerAliveInterval=20 -o ServerAliveCountMax=3 \
            -i "$HOME/.ssh/id_ed25519" \
            -L "$RUNTIME_DIRECTORY/$address:127.0.0.1:45876" \
            "fbad@$address"
        '';
      };

      tunnels = lib.genAttrs' [ "butter" "toast" ] (
        name:
        lib.nameValuePair "beszel-tunnel-${name}" {
          Service = {
            ExecStart = "${lib.getExe tunnel} ${name}";
            RuntimeDirectory = "beszel-tunnel-${name}";
            RuntimeDirectoryMode = "0700";
            Restart = "always";
            RestartSec = "5s";
          };
          Install.WantedBy = [ "default.target" ];
        }
      );
    in
    {
      home-manager.users.fbad.systemd.user.services = tunnels // {
        beszel-agent = {
          Unit = {
            Wants = [ "beszel-hub.service" ];
            After = [ "beszel-hub.service" ];
          };
          Service = {
            ExecStartPre = ''
              ${pkgs.runtimeShell} -c '${pkgs.openssh}/bin/ssh-keygen -y -f "$1" > "$2"' sh %S/beszel-hub/beszel_data/id_ed25519 %t/beszel-agent/hub.pub
            '';
            ExecStart = "${pkgs.beszel}/bin/beszel-agent";
            Environment = [
              "LISTEN=%t/beszel-agent/agent.sock"
              "KEY_FILE=%t/beszel-agent/hub.pub"
              "DATA_DIR=%S/beszel-agent"
              "DOCKER_HOST="
              "SKIP_SYSTEMD_LOGS=true"
            ];
            RuntimeDirectory = "beszel-agent";
            RuntimeDirectoryMode = "0700";
            StateDirectory = "beszel-agent";
            StateDirectoryMode = "0700";
            NoNewPrivileges = true;
            UMask = "0077";
            Restart = "on-failure";
            RestartSec = "5s";
          };
          Install.WantedBy = [ "default.target" ];
        };

        beszel-hub = {
          Service = {
            ExecStartPre = [
              "${hub} migrate up"
              "${hub} migrate history-sync"
            ];
            ExecStart = "${hub} serve --http=127.0.0.1:8090 --origins=http://127.0.0.1:8090";
            Environment = [
              "APP_URL=http://127.0.0.1:8090"
              "AUTO_LOGIN=fbad@laptop.local"
            ];
            StateDirectory = "beszel-hub";
            StateDirectoryMode = "0700";
            WorkingDirectory = "%S/beszel-hub";
            NoNewPrivileges = true;
            UMask = "0077";
            Restart = "on-failure";
            RestartSec = "5s";
          };
          Install.WantedBy = [ "default.target" ];
        };
      };
    };
}
