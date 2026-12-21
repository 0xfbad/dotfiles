pkgs:
pkgs.writeShellApplication {
  name = "secret";
  runtimeInputs = with pkgs; [
    secretspec
    jq
  ];
  text = ''
    name=''${1:?usage, secret <name> [json key]...}
    shift

    value=$(secretspec get -f "$HOME/dotfiles/secretspec.toml" -P default "$name" --reason "read $name $*")

    if [ $# = 0 ]; then
      printf '%s\n' "$value"
      exit
    fi

    jq -er --args 'getpath($ARGS.positional)' "$@" <<< "$value"
  '';
}
