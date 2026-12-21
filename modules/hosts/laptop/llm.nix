_: {
  flake.modules.nixos.laptopConfiguration =
    { lib, pkgs, ... }:
    let
      pi = lib.getExe pkgs.pi-coding-agent;

      tunnelPorts.toast = 18090;

      balancerPort = 18080;

      haproxyConfig = pkgs.writeText "llm-balancer.cfg" ''
          global
            log stdout format raw local0 info

          defaults
            mode http
            log global
            option httplog
            option redispatch
            retries 2
            timeout connect 5s
            timeout client 1h
            timeout server 1h
            timeout queue 1h

          frontend llm
            bind 127.0.0.1:${toString balancerPort}
            http-request capture req.hdr(x-session-affinity) len 40
            default_backend inferzero

          backend inferzero
            balance roundrobin
            stick-table type string len 64 size 10k
            stick on req.hdr(x-session-affinity) # kv and prefix caches stay on the server that built them
            option httpchk GET /health
            http-check expect status 200
            default-server check inter 5s fall 2 rise 1 maxconn 1 # serverz runs one slot, extra requests queue here
        ${lib.concatStrings (
          lib.mapAttrsToList (host: port: "    server ${host} 127.0.0.1:${toString port}\n") tunnelPorts
        )}'';

      provider = {
        baseUrl = "http://127.0.0.1:${toString balancerPort}/v1";
        api = "openai-completions";
        apiKey = "none";
        models = [
          {
            id = "qwen4-abliterated";
            name = "Qwen4 35B-A3B abliterated";
            reasoning = true;
            input = [ "text" ];
            contextWindow = 131072;
            maxTokens = 32768;

            cost = {
              input = 0;
              output = 0;
              cacheRead = 0;
              cacheWrite = 0;
            };

            compat = {
              thinkingFormat = "qwen";
              supportsReasoningEffort = true;
              thinkingTokenBudgetField = "thinking_token_budget";
              maxTokensField = "max_tokens";
              sendSessionAffinityHeaders = true;
              sessionAffinityFormat = "openai";
            };
          }
        ];
      };

      secret = import ../../_secret.nix pkgs;

      tunnel = pkgs.writeShellApplication {
        name = "llm-tunnel";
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
            -L "127.0.0.1:$2:127.0.0.1:8090" \
            "fbad@$address"
        '';
      };

      tunnels = lib.mapAttrs' (
        host: port:
        lib.nameValuePair "llm-${host}" {
          Unit.StartLimitIntervalSec = 0;
          Service = {
            ExecStart = "${lib.getExe tunnel} ${host} ${toString port}";
            Restart = "always";
            RestartSec = "30s";
          };
          Install.WantedBy = [ "default.target" ];
        }
      ) tunnelPorts;

      balancer = {
        Unit = {
          Wants = map (name: "${name}.service") (lib.attrNames tunnels);
          After = map (name: "${name}.service") (lib.attrNames tunnels);
        };
        Service = {
          ExecStart = "${pkgs.haproxy}/bin/haproxy -db -f ${haproxyConfig}";
          Restart = "always";
          RestartSec = "5s";
        };
        Install.WantedBy = [ "default.target" ];
      };
    in
    {
      home-manager.users.fbad = {
        home.packages = [ pkgs.pi-coding-agent ];

        home.file.".pi/agent/models.json".text = builtins.toJSON {
          providers.homelab = provider;
        };

        programs.t3code.userSettings.providerInstances.pi = {
          driver = "pi";
          enabled = true;
          config = {
            binaryPath = pi;
            launchArgs = "--tools ${
              lib.concatStringsSep "," [
                "read"
                "bash"
                "edit"
                "write"
                "grep"
                "find"
                "ls"
                "tool_search"
                "search_web"
                "read_url_content"
                "find_text_in_url_content"
                "mcp__t3-code__delegate_task"
                "mcp__t3-code__task_status"
                "mcp__t3-code__task_cancel"
                "mcp__t3-code__orchestrator_capabilities"
                "mcp__t3-code__t3_thread_read"
                "mcp__t3-code__request_secret"
              ]
            }";
          };
        };

        systemd.user.services = tunnels // {
          llm-balancer = balancer;
        };
      };
    };
}
