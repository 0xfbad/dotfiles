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

      t3code = import ../_t3code.nix {
        inherit inputs pkgs;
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
