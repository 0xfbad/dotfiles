{ inputs, ... }: {
  flake.modules.nixos.flatpak = { ... }: {
    imports = [
      inputs.nix-flatpak.nixosModules.nix-flatpak
    ];

    services.flatpak = {
      enable = true;
      packages = [
        "org.vinegarhq.Sober"
        "io.github.unknownskl.greenlight"
      ];

      # niri nvidia typing bug, vinegarhq/sober#1553
      overrides.settings."org.vinegarhq.Sober".Environment.SOBER_USE_NEW_TEXT_RENDERER = "1";

      update = {
        auto = {
          enable = true;
          onCalendar = "daily";
        };
        onActivation = false;
      };

      uninstallUnused = true;
    };
  };
}
