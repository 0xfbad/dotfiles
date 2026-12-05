_: {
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

      t3codeUnwrapped = pkgs.t3code.unwrapped.overrideAttrs (old: {
        postPatch = old.postPatch + ''
          substituteInPlace apps/server/src/telemetry/Identify.ts \
            --replace-fail '  const codexTokens = yield* readJsonIdentityFile(' '  const environment = yield* HostProcess.Environment;
            if (environment.T3CODE_TELEMETRY_ENABLED === "false") {
              return { codexTokens: Option.none(), claudeJson: Option.none() };
            }
            const codexTokens = yield* readJsonIdentityFile('
        '';
      });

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
          exec ${config.programs.claude-code.finalPackage}/bin/claude "''${args[@]}"
        '';
      };
    in
    {
      home.sessionVariables = telemetryEnvironment;
      systemd.user.sessionVariables = telemetryEnvironment;

      programs.t3code = {
        enable = true;
        package =
          (pkgs.t3code.override {
            enableClaude = true;
            claude-code = claude;
            codex = config.programs.codex.package;
            enableJujutsu = true;
            t3code-unwrapped = t3codeUnwrapped;
          }).overrideAttrs
            (old: {
              buildCommand = old.buildCommand + ''
                telemetryArgs=(
                  --set T3CODE_OTEL_SDK_DISABLED "${telemetryEnvironment.T3CODE_OTEL_SDK_DISABLED}"
                  --set T3CODE_TELEMETRY_ENABLED "${telemetryEnvironment.T3CODE_TELEMETRY_ENABLED}"
                )

                wrapProgram "$out/bin/t3" "''${telemetryArgs[@]}"
                wrapProgram "$out/bin/t3code-desktop" "''${telemetryArgs[@]}" \
                  --set T3CODE_DESKTOP_LAUNCHER_PATH "$out/bin/t3code-desktop"
              '';
            });
      };
    };
}
