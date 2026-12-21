{ inputs, ... }:
{
  flake.modules.homeManager.t3code =
    {
      config,
      pkgs,
      ...
    }:
    let
      telemetryEnvironment = {
        T3CODE_OTEL_SDK_DISABLED = "true";
        T3CODE_TELEMETRY_ENABLED = "false";
      };

      # TEMP sdk sessions read code mode only from the env block of --settings, drop once t3 code turns code mode on itself
      claude = pkgs.writeShellApplication {
        name = "claude";
        runtimeInputs = [ pkgs.jq ];
        text = ''
          code_mode() {
            local set='.env.CLAUDE_CODE_EXPERIMENTAL_CODE_MODE = "1"'

            if [[ $1 == "{"* ]]; then
              jq -c "$set" <<<"$1"
            else
              jq -c "$set" "$1"
            fi
          }

          args=()
          while [ $# -gt 0 ]; do
            case $1 in
              --settings)
                # code mode refuses the t3-code entrypoint, sdk-ts is the sdk default
                export CLAUDE_CODE_ENTRYPOINT=sdk-ts
                args+=(--settings "$(code_mode "$2")")
                shift 2
                ;;
              --settings=*)
                export CLAUDE_CODE_ENTRYPOINT=sdk-ts
                args+=(--settings "$(code_mode "''${1#--settings=}")")
                shift
                ;;
              *)
                args+=("$1")
                shift
                ;;
            esac
          done
          exec ${config.home.profileDirectory}/bin/claude "''${args[@]}"
        '';
      };

      t3codeBase = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.t3code;

      t3codeUnwrapped = t3codeBase.unwrapped.overrideAttrs (old: {
        nativeBuildInputs = old.nativeBuildInputs ++ [ pkgs.jq ];

        # t3 connect calls clerk on launch
        env = removeAttrs old.env [
          "T3CODE_CLERK_CLI_OAUTH_CLIENT_ID"
          "T3CODE_CLERK_JWT_TEMPLATE"
          "T3CODE_CLERK_PUBLISHABLE_KEY"
          "T3CODE_RELAY_URL"
        ];

        # app name keys saved logins
        postInstall = old.postInstall + ''
          jq '.name = "t3code" | del(.productName)' apps/desktop/package.json > renamed-package.json
          mv renamed-package.json "$desktop/libexec/t3code/apps/desktop/package.json"
        '';
      });

      t3code = t3codeBase.override {
        t3code-unwrapped = t3codeUnwrapped;
        providerPackages = [
          claude
          pkgs.gh
          pkgs.git
          pkgs.jujutsu
        ];
      };
    in
    {
      home.sessionVariables = telemetryEnvironment;
      systemd.user.sessionVariables = telemetryEnvironment;

      programs.t3code = {
        enable = true;
        package = pkgs.symlinkJoin {
          inherit (t3code) pname version;
          paths = [
            t3code
            t3code.desktop
          ];
          nativeBuildInputs = [ pkgs.makeWrapper ];
          postBuild = ''
            telemetryArgs=(
              --set T3CODE_OTEL_SDK_DISABLED "${telemetryEnvironment.T3CODE_OTEL_SDK_DISABLED}"
              --set T3CODE_TELEMETRY_ENABLED "${telemetryEnvironment.T3CODE_TELEMETRY_ENABLED}"
            )

            wrapProgram "$out/bin/t3" "''${telemetryArgs[@]}"
            wrapProgram "$out/bin/t3code-desktop" "''${telemetryArgs[@]}" \
              --set T3CODE_DESKTOP_LAUNCHER_PATH "$out/bin/t3code-desktop"
          '';
        };
      };
    };
}
