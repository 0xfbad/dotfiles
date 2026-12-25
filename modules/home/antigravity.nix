_: {
  flake.modules.homeManager.antigravity =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cc = "${config.home.homeDirectory}/dotfiles/modules/home/claude-code";

      agyBin = "${config.home.homeDirectory}/.local/bin/agy"; # t3 overrides HOME

      agy = pkgs.writeShellApplication {
        name = "agy";
        runtimeEnv = import ./claude-code/_agent-git-env.nix "${cc}/hooks/agent_git.py" // {
          AGY_CLI_DISABLE_AUTO_UPDATE = "true"; # agy 1.5.13 ignores any value but the literal true
        };
        text = ''
          # only the acp subcommand defines --disable-telemetry
          if [ "''${1-}" = acp ]; then
            shift
            exec "${agyBin}" acp --disable-telemetry "$@"
          fi

          exec "${agyBin}" "$@"
        '';
      };

      agy-update = pkgs.writeShellApplication {
        name = "agy-update";
        runtimeInputs = with pkgs; [
          coreutils
          curl
          gnutar
          gzip
          jq
        ];
        text = ''
          # anonymity.nix blocks this host, dns.google resolves it for this one fetch
          manifest=$(curl -fsSL --doh-url https://dns.google/dns-query https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/linux_amd64.json)
          version=$(jq -r .version <<<"$manifest")

          if [ "$(AGY_CLI_DISABLE_AUTO_UPDATE=true "$HOME/.local/bin/agy" --version 2>/dev/null)" = "$version" ]; then
            echo "agy $version is current"
            exit 0
          fi

          staging=$(mktemp -d)
          trap 'rm -rf "$staging"' EXIT
          curl -fsSL -o "$staging/agy.tar.gz" "$(jq -r .url <<<"$manifest")"
          echo "$(jq -r .sha512 <<<"$manifest")  $staging/agy.tar.gz" | sha512sum --check --quiet
          tar -xzf "$staging/agy.tar.gz" -C "$staging" antigravity
          install -Dm755 "$staging/antigravity" "$HOME/.local/bin/agy"
          echo "agy $version installed"
        '';
      };

      git-guard = pkgs.writeShellApplication {
        name = "agy-git-guard";
        runtimeInputs = with pkgs; [
          bash
          coreutils
          gnugrep
          gawk
          jq
          python3
          git
        ];
        text = ''
          in=$(cat)
          cd "$(jq -r '.toolCall.args.Cwd // .cwd // "."' <<<"$in")" || true

          if ! out=$(jq '{tool_input: {command: .toolCall.args.CommandLine}}' <<<"$in" | ${cc}/hooks/git-guard.sh); then
            echo '{"decision": "deny", "reason": "git guard failed, tell the user"}'
            exit 0
          fi

          if [ -z "$out" ]; then
            echo '{"decision": "ask"}'
            exit 0
          fi

          jq '{decision: .hookSpecificOutput.permissionDecision, reason: .hookSpecificOutput.permissionDecisionReason}' <<<"$out"
        '';
      };

      comment-guard = pkgs.writeShellApplication {
        name = "agy-comment-guard";
        runtimeInputs = with pkgs; [
          gawk
          jq
          python3
        ];
        text = ''
          # replaying each chunk as a claude code edit keeps the check to the changed lines
          findings=$(jq -c '
            select((.error // "") == "")
            | .toolCall.args as $a
            | ($a.TargetFile // $a.target_file) as $file
            | if $a.ReplacementChunks then
                $a.ReplacementChunks[] | {tool_name: "Edit", tool_input: {file_path: $file, old_string: .TargetContent, new_string: .ReplacementContent, replace_all: (.AllowMultiple // false)}}
              elif $a.CodeContent then
                {tool_name: "Write", tool_input: {file_path: $file, content: $a.CodeContent}}
              else
                empty
              end
          ' | while read -r edit; do
            ${cc}/hooks/comment-guard.py <<<"$edit" | jq -r .reason
          done | awk '!seen[$0]++')

          if [ -z "$findings" ]; then
            echo '{}'
            exit 0
          fi

          # overwriteResult is a PostToolHookResult field the 1.5.13 hooks doc leaves out
          jq -n --arg r "$findings" '{overwriteResult: ("The edit was applied. " + $r)}'
        '';
      };
    in
    {
      home.packages = [ agy ];

      xdg.dataFile."update.d/agy".source = lib.getExe agy-update;
      xdg.dataFile."update.d/agy-clean".source = pkgs.writeShellScript "agy-clean" ''
        exec ${lib.getExe agy} conversations clean --older-than 180d --yes
      '';

      home.file.".gemini/GEMINI.md".source = config.lib.file.mkOutOfStoreSymlink "${cc}/CLAUDE.md";
      home.file.".gemini/config/skills".source = config.lib.file.mkOutOfStoreSymlink "${cc}/skills";

      home.file.".gemini/config/hooks.json".text = builtins.toJSON {
        git-guard.PreToolUse = [
          {
            matcher = "run_command";
            hooks = [
              {
                type = "command";
                command = lib.getExe git-guard;
              }
            ];
          }
        ];
        comment-guard.PostToolUse = [
          {
            matcher = "^(write_to_file|replace_file_content|multi_replace_file_content|edit_file)$";
            hooks = [
              {
                type = "command";
                command = lib.getExe comment-guard;
                timeout = 10;
              }
            ];
          }
        ];
      };

      programs.antigravity-cli = {
        enable = true;
        package = null;
        mutableSettings = true; # agy writes mcp_config.json and settings.json from its own panels

        settings.showFeedbackSurvey = false;
        settings.showTips = false;
        permissions.ask = map (tool: "mcp(canvas/${tool})") (lib.attrNames config.canvas.codexServer.tools);

        mcpServers = {
          excalidraw.url = config.programs.mcp.servers.excalidraw.url;
          canvas.command = config.canvas.codexServer.command; # programs.mcp.servers.canvas is unscoped
        };
      };

      programs.t3code.userSettings.providerInstances.antigravity = {
        driver = "antigravity";
        enabled = true;
        config.binaryPath = lib.getExe agy;
      };
    };
}
