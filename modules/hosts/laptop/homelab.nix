_: {
  flake.modules.nixos.laptopConfiguration =
    { pkgs, ... }:
    let
      secret = import ../../_secret.nix pkgs;

      homelab = pkgs.writeShellApplication {
        name = "homelab";
        runtimeInputs = [
          secret
          pkgs.secretspec
          pkgs.jq
        ];
        text = ''
          dots=$HOME/dotfiles
          host=''${1:?usage, homelab <host> [action] or homelab edit}

          if [ "$host" = edit ]; then
            file=$(mktemp -p "$XDG_RUNTIME_DIR" --suffix=.json)
            trap 'rm -f "$file"' EXIT

            secret HOMELAB > "$file"
            "$EDITOR" "$file"

            until jq -e 'has("shared") and has("router") and has("wan")' "$file" > /dev/null; do
              read -rp "not valid, press enter to edit again"
              "$EDITOR" "$file"
            done

            secretspec set -f "$dots/secretspec.toml" -P default HOMELAB --from-file "$file" --reason "edit homelab values"
            exit
          fi

          action=''${2:-switch}

          if ! address=$(secret HOMELAB wan "$host"); then
            echo "no wan address for $host" >&2
            exit 1
          fi

          target=fbad@$address
          route=()

          if [ "$host" = icebox ]; then
            gateway=$(secret HOMELAB wan butter)
            route=(-J "fbad@$gateway")
            export NIX_SSHOPTS="''${NIX_SSHOPTS-} ''${route[*]}"
          fi

          if [ "$(ssh "''${route[@]}" "$target" cat /proc/sys/kernel/hostname)" != "$host" ]; then
            echo "the wan address for $host belongs to another box" >&2
            exit 1
          fi

          HOMELAB=$(secret HOMELAB)
          export HOMELAB

          set -- "$action" --impure --flake "$dots#$host" --target-host "$target" --build-host "$target"

          case $action in
            switch | boot | test | dry-activate) set -- "$@" --elevate sudo --ask-elevate-password ;;
          esac

          exec nixos-rebuild "$@"
        '';
      };
    in
    {
      home-manager.users.fbad.home.packages = [ homelab ];
    };
}
