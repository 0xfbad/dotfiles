{
  inputs,
  pkgs,
  providerPackages,
}:
let
  base = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.t3code;
in
base.override {
  inherit providerPackages;

  t3code-unwrapped = base.unwrapped.overrideAttrs (old: {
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
}
