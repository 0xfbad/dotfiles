{
  self,
  inputs,
  lib,
  ...
}:
let
  homelab = builtins.getEnv "HOMELAB";

  private = lib.mapAttrs (name: config: {
    _file = "HOMELAB.${name}";
    inherit config;
  }) (builtins.fromJSON homelab);

  nixos =
    specialArgs: host:
    inputs.nixpkgs.lib.nixosSystem {
      inherit specialArgs;
      modules = [
        self.modules.nixos."${host}Configuration"
        { system.configurationRevision = self.rev or self.dirtyRev or null; }
      ];
    };
in
{
  flake.modules.nixos.workstation.imports = with self.modules.nixos; [
    base
    common
    niri
    greetd
    nvidia
    audio
    virtualization
    anonymity
    networking
    flatpak
    yubikey
    homeManager
  ];

  flake.nixosConfigurations =
    lib.genAttrs [ "desktop" "laptop" ] (nixos { })
    # pure evaluation has no HOMELAB, the servers only exist under secretspec run with --impure
    // lib.optionalAttrs (homelab != "") (
      lib.genAttrs [ "butter" "toast" ] (nixos {
        inherit private;
      })
    );
}
