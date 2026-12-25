_: {
  flake.modules.homeManager.codex =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      dots = "${config.home.homeDirectory}/dotfiles";
      cc = "${dots}/modules/home/claude-code";

      codex = pkgs.writeShellApplication {
        name = "codex";
        text = ''
          exec "$HOME/.local/bin/codex" "$@"
        '';
      };

      codex-update = pkgs.writeShellApplication {
        name = "codex-update";
        runtimeInputs = with pkgs; [
          coreutils
          curl
          findutils
          gawk
          gnugrep
          gnused
          gnutar
          gzip
        ];
        text = ''
          # the installer appends to a shell profile when its bin directory is not in PATH
          export PATH="$HOME/.local/bin:$PATH"

          curl -fsSL https://chatgpt.com/codex/install.sh | CODEX_NON_INTERACTIVE=1 sh

          find "$HOME/.codex/sessions" -name 'rollout-*.jsonl*' -mtime +180 -printf '%f\n' \
            | sed -E 's/^rollout-.{19}-(.{36})\..*/\1/' \
            | while read -r id; do
              # fails for subagents already deleted with their parent
              codex delete --force "$id" </dev/null >/dev/null 2>&1 || true
            done
        '';
      };
    in
    {
      home.packages = [ codex ];

      xdg.dataFile."update.d/codex".source = lib.getExe codex-update;

      home.file.".codex/AGENTS.md".source = config.lib.file.mkOutOfStoreSymlink "${cc}/CLAUDE.md";
      home.file.".agents/skills".source = config.lib.file.mkOutOfStoreSymlink "${cc}/skills";

      programs.codex = {
        enable = true;
        package = null;
        mutableSettings = true; # the tui and t3 also write config.toml

        settings = {
          check_for_update_on_startup = false;
          features.daemon_auto_start = false; # the daemon updates codex by itself, nixpkgs patched it off
          features.apps = true;
          features.memories = false;
          apps._default.enabled = false;
          apps.connector_openai_audiogen.enabled = true;
          tui.show_tooltips = false;
          analytics.enabled = false;
          feedback.enabled = false;
          otel = {
            exporter = "none";
            trace_exporter = "none";
            metrics_exporter = "none";
          };
          approvals_reviewer = "auto_review";
          sandbox_workspace_write.network_access = true;
          shell_environment_policy.set = import ../claude-code/_agent-git-env.nix "${cc}/hooks/agent_git.py";
        };
      };
    };

  flake.modules.nixos.codex =
    { config, ... }:
    let
      hooks = "${config.users.users.fbad.home}/dotfiles/modules/home/claude-code/hooks";
    in
    {
      # codex trusts system hooks without approval in the tui
      environment.etc."codex/hooks.json".text = builtins.toJSON {
        hooks.PreToolUse = [
          {
            matcher = "Bash";
            hooks = [
              {
                type = "command";
                command = "${hooks}/git-guard.sh";
              }
            ];
          }
        ];

        hooks.PostToolUse = [
          {
            matcher = "^(apply_patch|Edit|Write)$";
            hooks = [
              {
                type = "command";
                command = "${hooks}/comment-guard.py";
                timeout = 10;
              }
            ];
          }
        ];
      };
    };
}
